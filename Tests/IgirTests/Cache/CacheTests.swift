import Foundation
import IgirCore
import Testing

@Suite("Cache")
struct CacheTests {
    private static let testCacheSize = 100

    private static func ensureTempRoot() async throws {
        let root = Temp.getTempDir()
        if !(await FsUtil.exists(root)) {
            try await FsUtil.mkdir(root, recursive: true)
        }
    }

    // MARK: - has

    @Test
    func hasReturnsFalseWhenEmpty() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            #expect(!(await cache.has(String(i))))
        }
    }

    @Test
    func hasReturnsTrueAfterSetting() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
            #expect(await cache.has(String(i)))
        }
    }

    // MARK: - keys / size

    @Test
    func keysEmptyWhenEmpty() async {
        let cache = Cache<Int>()
        #expect(await cache.keys().isEmpty)
    }

    @Test
    func keysReturnsCorrectKeys() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
        }
        let expected = Set((0..<Self.testCacheSize).map(String.init))
        #expect(await cache.keys() == expected)
    }

    @Test
    func sizeZeroWhenEmpty() async {
        let cache = Cache<Int>()
        #expect(await cache.size() == 0)
    }

    @Test
    func sizeAfterSetting() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
            #expect(await cache.size() == i + 1)
        }
    }

    // MARK: - get

    @Test
    func getUndefinedWhenEmpty() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            #expect(await cache.get(String(i)) == nil)
        }
    }

    @Test
    func getReturnsAfterSetting() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
            #expect(await cache.get(String(i)) == i)
        }
    }

    // MARK: - getOrCompute

    @Test
    func getOrComputeComputesWhenMissing() async throws {
        let cache = Cache<Int>()
        let computed = LockedCounter()
        for i in 0..<Self.testCacheSize {
            let value = try await cache.getOrCompute(String(i)) { key in
                computed.increment()
                return Int(key) ?? 0
            }
            #expect(value == i)
        }
        #expect(computed.value == Self.testCacheSize)
    }

    @Test
    func getOrComputeSkipsWhenPresent() async throws {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
        }
        let computed = LockedCounter()
        for i in 0..<Self.testCacheSize {
            let value = try await cache.getOrCompute(String(i)) { key in
                computed.increment()
                return Int(key) ?? 0
            }
            #expect(value == i)
        }
        #expect(computed.value == 0)
    }

    // MARK: - set / delete

    @Test
    func setMissingKey() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
            #expect(await cache.get(String(i)) == i)
        }
    }

    @Test
    func setExistingKey() async {
        let cache = Cache<Int>()
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
            await cache.set(String(i), i * 2)
            #expect(await cache.get(String(i)) == i * 2)
        }
    }

    @Test
    func deleteSingleKey() async {
        let cache = Cache<String>()
        await cache.set("key", "value")
        #expect(await cache.has("key"))
        await cache.delete("key")
        #expect(!(await cache.has("key")))
    }

    @Test
    func deleteRegexMatchedKeys() async throws {
        let cache = Cache<String>()
        await cache.set("key1", "value")
        await cache.set("key2", "value")
        await cache.set("key3", "value")
        let regex = try NSRegularExpression(pattern: "key[12]")
        await cache.delete(matching: regex)
        #expect(!(await cache.has("key1")))
        #expect(!(await cache.has("key2")))
        #expect(await cache.has("key3"))
    }

    // MARK: - load / save

    @Test
    func loadNonexistentFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("cache"))
        #expect(!(await FsUtil.exists(tempFile)))
        let cache = Cache<Int>(props: CacheProps(filePath: tempFile))
        _ = try await cache.load()
    }

    @Test
    func loadEmptyFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("cache"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        let cache = Cache<Int>(props: CacheProps(filePath: tempFile))
        _ = try await cache.load()
    }

    @Test
    func loadAfterSavingPopulatedCache() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("cache"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let firstCache = Cache<Int>(props: CacheProps(filePath: tempFile))
        for i in 0..<Self.testCacheSize {
            await firstCache.set(String(i), i)
        }
        try await firstCache.save()

        #expect(await FsUtil.exists(tempFile))

        let secondCache = Cache<Int>(props: CacheProps(filePath: tempFile))
        _ = try await secondCache.load()
        #expect(await secondCache.size() == Self.testCacheSize)
        #expect(await secondCache.keys() == Set((0..<Self.testCacheSize).map(String.init)))
        for i in 0..<Self.testCacheSize {
            #expect(await secondCache.get(String(i)) == i)
        }
    }

    @Test
    func saveDoesNotWriteEmptyCache() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("cache"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let cache = Cache<Int>(props: CacheProps(filePath: tempFile))
        try await cache.save()
        #expect(!(await FsUtil.exists(tempFile)))
    }

    @Test
    func saveWritesPopulatedCache() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("cache"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let cache = Cache<Int>(props: CacheProps(filePath: tempFile))
        for i in 0..<Self.testCacheSize {
            await cache.set(String(i), i)
        }
        try await cache.save()
        #expect(await FsUtil.exists(tempFile))
    }

    // MARK: - getOrComputeAllKeys

    @Test
    func getOrComputeAllKeysComputesWhenAllMissing() async throws {
        let cache = Cache<Int>()
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAllKeys(["a", "b", "c"]) {
            computed.increment()
            return ["a": 1, "b": 2, "c": 3]
        }
        #expect(result == ["a": 1, "b": 2, "c": 3])
        #expect(computed.value == 1)
    }

    @Test
    func getOrComputeAllKeysUsesCacheWhenAllPresent() async throws {
        let cache = Cache<Int>()
        await cache.set("a", 1)
        await cache.set("b", 2)
        await cache.set("c", 3)
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAllKeys(["a", "b", "c"]) {
            computed.increment()
            return [:]
        }
        #expect(result == ["a": 1, "b": 2, "c": 3])
        #expect(computed.value == 0)
    }

    @Test
    func getOrComputeAllKeysComputesWhenSomeMissing() async throws {
        let cache = Cache<Int>()
        await cache.set("a", 1)
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAllKeys(["a", "b"]) {
            computed.increment()
            return ["a": 10, "b": 20]
        }
        #expect(result == ["a": 10, "b": 20])
        #expect(computed.value == 1)
        #expect(await cache.get("a") == 10)
        #expect(await cache.get("b") == 20)
    }

    @Test
    func getOrComputeAllKeysEmptyKeys() async throws {
        let cache = Cache<Int>()
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAllKeys([]) {
            computed.increment()
            return [:]
        }
        #expect(result.isEmpty)
        #expect(computed.value == 0)
    }

    // MARK: - getOrComputeAnyKeys

    @Test
    func getOrComputeAnyKeysEmptyReturnsNil() async throws {
        let cache = Cache<Int>()
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAnyKeys([]) {
            computed.increment()
            return 42
        }
        #expect(result == nil)
        #expect(computed.value == 0)
    }

    @Test
    func getOrComputeAnyKeysComputesWhenAllMissing() async throws {
        let cache = Cache<Int>()
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAnyKeys(["a", "b", "c"]) {
            computed.increment()
            return 42
        }
        #expect(result == 42)
        #expect(computed.value == 1)
        #expect(await cache.get("a") == 42)
        #expect(await cache.get("b") == 42)
        #expect(await cache.get("c") == 42)
    }

    @Test
    func getOrComputeAnyKeysUsesExisting() async throws {
        let cache = Cache<Int>()
        await cache.set("b", 99)
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAnyKeys(["a", "b", "c"]) {
            computed.increment()
            return 42
        }
        #expect(result == 99)
        #expect(computed.value == 0)
    }

    @Test
    func getOrComputeAnyKeysRecomputesWhenPredicateTrue() async throws {
        let cache = Cache<Int>()
        await cache.set("a", 1)
        await cache.set("b", 1)
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAnyKeys(["a", "b"], runnable: {
            computed.increment()
            return 42
        }, shouldRecompute: { value in
            value < 10
        })
        #expect(result == 42)
        #expect(computed.value == 1)
        #expect(await cache.get("a") == 42)
        #expect(await cache.get("b") == 42)
    }

    @Test
    func getOrComputeAnyKeysSkipsWhenPredicateFalse() async throws {
        let cache = Cache<Int>()
        await cache.set("a", 100)
        let computed = LockedCounter()
        let result = try await cache.getOrComputeAnyKeys(["a", "b"], runnable: {
            computed.increment()
            return 42
        }, shouldRecompute: { value in
            value < 10
        })
        #expect(result == 100)
        #expect(computed.value == 0)
    }
}

/// Thread-safe counter for async compute callbacks.
private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        defer { lock.unlock() }
        count += 1
    }
}
