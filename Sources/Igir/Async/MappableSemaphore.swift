import Foundation

private final class ErrorBox: @unchecked Sendable {
    var value: Error?
}

/// Actor-backed counting semaphore matching async-mutex Semaphore behavior.
public actor MappableSemaphore {
    private let threads: Int
    private var value: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(threads: Int) {
        self.threads = threads
        self.value = threads
    }

    public func openLocks() -> Int {
        threads - max(value, 0)
    }

    public func runExclusive<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        await acquire()
        defer { release() }
        return try await body()
    }

    public func cancel() {
        while !waiters.isEmpty {
            waiters.removeFirst().resume()
        }
    }

    public func map<IN: Sendable, OUT: Sendable>(
        _ values: [IN],
        callback: @escaping @Sendable (IN) async throws -> OUT
    ) async throws -> [OUT] {
        if values.isEmpty { return [] }

        let firstError = ErrorBox()

        let indexedResults = try await withThrowingTaskGroup(of: (Int, OUT).self) { group in
            for (index, value) in values.enumerated() {
                group.addTask {
                    let result = try await self.runExclusive {
                        if let error = firstError.value {
                            throw error
                        }
                        do {
                            return try await callback(value)
                        } catch {
                            if firstError.value == nil {
                                firstError.value = error
                            }
                            await self.cancel()
                            throw error
                        }
                    }
                    return (index, result)
                }
            }

            var output = Array<OUT?>(repeating: nil, count: values.count)
            for try await (index, result) in group {
                output[index] = result
            }
            return output
        }

        if let firstError = firstError.value {
            throw firstError
        }

        return indexedResults.compactMap { $0 }
    }

    private func acquire() async {
        if value > 0 {
            value -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if !waiters.isEmpty {
            waiters.removeFirst().resume()
        } else {
            value += 1
        }
    }
}
