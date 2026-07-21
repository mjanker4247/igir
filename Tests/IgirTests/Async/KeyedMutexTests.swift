import Foundation
import IgirCore
import Testing

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    private(set) var maxValue = 0

    func increment() {
        lock.lock()
        value += 1
        maxValue = max(maxValue, value)
        lock.unlock()
    }

    func decrement() {
        lock.lock()
        value -= 1
        lock.unlock()
    }
}

private final class LockedArray<Element: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Element] = []

    func append(_ value: Element) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }

    var snapshot: [Element] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

@Suite("KeyedMutex")
struct KeyedMutexTests {
    @Test
    func runExclusiveGloballySerializesCallbacks() async throws {
        let mutex = KeyedMutex()
        let counter = LockedCounter()
        let body: @Sendable () async throws -> String = {
            counter.increment()
            try? await Task.sleep(nanoseconds: 5_000_000)
            counter.decrement()
            return "ok"
        }

        async let a = mutex.runExclusiveGlobally(body)
        async let b = mutex.runExclusiveGlobally(body)
        let results = try await [a, b]

        #expect(counter.maxValue == 1)
        #expect(results == ["ok", "ok"])
    }

    @Test
    func runExclusiveForKeysDoesNotDeadlockOnOppositeKeyOrder() async throws {
        let mutex = KeyedMutex()
        async let first: Void = mutex.runExclusiveForKeys(["X", "Y"]) {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        async let second: Void = mutex.runExclusiveForKeys(["Y", "X"]) {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        _ = try await (first, second)
    }

    @Test
    func runExclusiveForKeyAllowsDifferentKeysInParallel() async throws {
        let mutex = KeyedMutex()
        let order = LockedArray<String>()

        async let a: Void = mutex.runExclusiveForKey("A") {
            order.append("A-start")
            try? await Task.sleep(nanoseconds: 10_000_000)
            order.append("A-end")
        }
        async let b: Void = mutex.runExclusiveForKey("B") {
            order.append("B-start")
            try? await Task.sleep(nanoseconds: 10_000_000)
            order.append("B-end")
        }
        _ = try await (a, b)

        #expect(order.snapshot.contains("A-start"))
        #expect(order.snapshot.contains("B-start"))
        #expect(order.snapshot.contains("A-end"))
        #expect(order.snapshot.contains("B-end"))
        // Different keys may finish in either order; only require both started before either finished.
        let snapshot = order.snapshot
        let aStart = snapshot.firstIndex(of: "A-start")!
        let bStart = snapshot.firstIndex(of: "B-start")!
        let aEnd = snapshot.firstIndex(of: "A-end")!
        let bEnd = snapshot.firstIndex(of: "B-end")!
        #expect(aStart < aEnd)
        #expect(bStart < bEnd)
        #expect(max(aStart, bStart) < min(aEnd, bEnd))
    }

    @Test
    func runExclusiveForKeySerializesSameKey() async throws {
        let mutex = KeyedMutex()
        let order = LockedArray<String>()

        async let a: Void = mutex.runExclusiveForKey("A") {
            order.append("A1-start")
            try? await Task.sleep(nanoseconds: 10_000_000)
            order.append("A1-end")
        }
        async let b: Void = mutex.runExclusiveForKey("A") {
            order.append("A2-start")
            try? await Task.sleep(nanoseconds: 10_000_000)
            order.append("A2-end")
        }
        _ = try await (a, b)

        #expect(order.snapshot == ["A1-start", "A1-end", "A2-start", "A2-end"])
    }

    @Test
    func runExclusiveForKeyReturnsCallbackValue() async throws {
        let mutex = KeyedMutex()
        let result = try await mutex.runExclusiveForKey("A") {
            await Task.yield()
            return "test-value"
        }
        #expect(result == "test-value")
    }

    @Test
    func supportsCustomMaxSize() async throws {
        let mutex = KeyedMutex(maxSize: 1)
        var isAExecuted = false
        try await mutex.runExclusiveForKey("A") {
            isAExecuted = true
            await Task.yield()
        }
        #expect(isAExecuted)

        try await mutex.runExclusiveForKey("B") {
            await Task.yield()
        }

        let result = try await mutex.runExclusiveForKey("A") {
            await Task.yield()
            return "ok"
        }
        #expect(result == "ok")
    }

    @Test
    func doesNotEvictLockedKeys() async throws {
        let mutex = KeyedMutex(maxSize: 2)
        var isBWasAcquired = false

        async let aPromise: Void = mutex.runExclusiveForKey("A") {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        try? await Task.sleep(nanoseconds: 10_000_000)

        try await mutex.runExclusiveForKey("B") {
            isBWasAcquired = true
            await Task.yield()
        }
        try await mutex.runExclusiveForKey("C") {
            await Task.yield()
        }
        _ = try await aPromise
        #expect(isBWasAcquired)
    }

    @Test
    func evictsLeastRecentlyUsedUnlockedKeyWhenMaxSizeExceeded() async throws {
        let mutex = KeyedMutex(maxSize: 2)
        try await mutex.runExclusiveForKey("A") { await Task.yield() }
        try await mutex.runExclusiveForKey("B") { await Task.yield() }
        try await mutex.runExclusiveForKey("C") { await Task.yield() }
        let result = try await mutex.runExclusiveForKey("A") {
            await Task.yield()
            return "ok"
        }
        #expect(result == "ok")
    }

    @Test
    func preservesExclusionUnderHeavyEvictionChurn() async throws {
        let mutex = KeyedMutex(maxSize: 1)
        let sharedKey = "shared"
        let counter = LockedCounter()

        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<50 {
                group.addTask {
                    try await mutex.runExclusiveForKey(sharedKey) {
                        counter.increment()
                        try? await Task.sleep(nanoseconds: 1_000_000)
                        counter.decrement()
                    }
                }
                group.addTask {
                    try await mutex.runExclusiveForKey("other-\(i)") {
                        await Task.yield()
                    }
                }
            }
            try await group.waitForAll()
        }

        #expect(counter.maxValue == 1)
    }

    @Test
    func runExclusiveForKeysSerializesOverlappingKeySets() async throws {
        let mutex = KeyedMutex()
        let counter = LockedCounter()
        let body: @Sendable () async throws -> Void = {
            counter.increment()
            try? await Task.sleep(nanoseconds: 5_000_000)
            counter.decrement()
        }

        async let a: Void = mutex.runExclusiveForKeys(["X", "Y"], body)
        async let b: Void = mutex.runExclusiveForKeys(["Y", "Z"], body)
        async let c: Void = mutex.runExclusiveForKeys(["X", "Z"], body)
        _ = try await (a, b, c)

        #expect(counter.maxValue == 1)
    }

    @Test
    func runExclusiveForKeysDoesNotDeadlockWithRandomPermutations() async throws {
        let mutex = KeyedMutex()
        let keys = ["A", "B", "C", "D", "E", "F"]

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<50 {
                group.addTask {
                    var shuffled = keys
                    for i in stride(from: shuffled.count - 1, through: 1, by: -1) {
                        let j = Int.random(in: 0...i)
                        shuffled.swapAt(i, j)
                    }
                    try await mutex.runExclusiveForKeys(shuffled) {
                        try? await Task.sleep(nanoseconds: 1_000_000)
                    }
                }
            }
            try await group.waitForAll()
        }
    }
}
