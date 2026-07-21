import Foundation

/// Per-key mutex with LRU eviction, ported from async-mutex KeyedMutex.
public actor KeyedMutex {
    private struct KeyMutexEntry {
        let semaphore: AsyncSemaphore
        var pendingLocks = 0
        var heldCount = 0
    }

    private var keyMutexes: [String: KeyMutexEntry] = [:]
    private var keyMutexesLru: [String] = []
    private let maxSize: Int?
    private let globalSemaphore = AsyncSemaphore(value: 1)

    public init(maxSize: Int? = nil) {
        self.maxSize = maxSize
    }

    public func runExclusiveGlobally<T: Sendable>(_ runnable: @Sendable () async throws -> T) async throws -> T {
        await globalSemaphore.acquire()
        do {
            let result = try await runnable()
            await globalSemaphore.release()
            return result
        } catch {
            await globalSemaphore.release()
            throw error
        }
    }

    public func runExclusiveForKey<T: Sendable>(
        _ key: String,
        _ runnable: @Sendable () async throws -> T
    ) async throws -> T {
        try await runExclusiveForKeys([key], runnable)
    }

    public func runExclusiveForKeys<T: Sendable>(
        _ keys: [String],
        _ runnable: @Sendable () async throws -> T
    ) async throws -> T {
        let uniqueKeys = Array(Set(keys)).sorted { $0.localizedCompare($1) == .orderedAscending }
        var acquired: [(String, KeyMutexEntry)] = []

        if uniqueKeys.allSatisfy({ keyMutexes[$0] != nil }) {
            for key in uniqueKeys {
                touchLru(key)
                var entry = keyMutexes[key]!
                entry.pendingLocks += 1
                keyMutexes[key] = entry
                acquired.append((key, entry))
            }
        } else {
            await globalSemaphore.acquire()
            do {
                let uniqueKeySet = Set(uniqueKeys)
                for key in uniqueKeys where keyMutexes[key] == nil {
                    keyMutexes[key] = KeyMutexEntry(semaphore: AsyncSemaphore(value: 1))
                }

                if let maxSize, keyMutexes.count > maxSize {
                    var keysToEvict = keyMutexes.count - maxSize
                    for lruKey in keyMutexesLru {
                        if keysToEvict <= 0 { break }
                        guard !uniqueKeySet.contains(lruKey),
                              let entry = keyMutexes[lruKey],
                              entry.heldCount == 0,
                              entry.pendingLocks == 0 else { continue }
                        keyMutexes.removeValue(forKey: lruKey)
                        keyMutexesLru.removeAll { $0 == lruKey }
                        keysToEvict -= 1
                    }
                }

                for key in uniqueKeys { touchLru(key) }

                acquired = uniqueKeys.map { key in
                    var entry = keyMutexes[key]!
                    entry.pendingLocks += 1
                    keyMutexes[key] = entry
                    return (key, entry)
                }
            } catch {
                await globalSemaphore.release()
                throw error
            }
            await globalSemaphore.release()
        }

        var lockedCount = 0
        do {
            for (key, entry) in acquired {
                await entry.semaphore.acquire()
                lockedCount += 1
                var updated = keyMutexes[key]!
                updated.pendingLocks -= 1
                updated.heldCount += 1
                keyMutexes[key] = updated
            }
            let result = try await runnable()
            await releaseAcquired(acquired.map(\.0))
            return result
        } catch {
            await releaseAcquired(acquired.prefix(lockedCount).map(\.0))
            for (key, _) in acquired.dropFirst(lockedCount) {
                var updated = keyMutexes[key]!
                updated.pendingLocks -= 1
                keyMutexes[key] = updated
            }
            throw error
        }
    }

    private func releaseAcquired(_ keys: [String]) async {
        for key in keys {
            guard var updated = keyMutexes[key], updated.heldCount > 0 else { continue }
            updated.heldCount -= 1
            keyMutexes[key] = updated
            await keyMutexes[key]!.semaphore.release()
        }
    }

    private func touchLru(_ key: String) {
        keyMutexesLru.removeAll { $0 == key }
        keyMutexesLru.append(key)
    }
}

private actor AsyncSemaphore {
    private var value: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(value: Int) {
        self.value = value
    }

    func acquire() async {
        if value > 0 {
            value -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            value += 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}
