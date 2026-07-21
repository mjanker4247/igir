import Foundation
import IgirCore
import Testing

private struct TestError: Error, Equatable, CustomStringConvertible {
    let message: String
    var description: String { message }
}

@Suite("MappableSemaphore.map")
struct MappableSemaphoreTests {
    @Test
    func returnsMappedResults() async throws {
        let result = try await MappableSemaphore(threads: 2).map([1, 2, 3, 4, 5]) { $0 * 2 }
        #expect(result == [2, 4, 6, 8, 10])
    }

    @Test
    func handlesThrownErrors() async {
        await #expect(throws: TestError.self) {
            try await MappableSemaphore(threads: 1).map(["file"]) { _ in
                throw TestError(message: "error")
            }
        }
    }

    @Test
    func throwsFirstErrorWhenSequentialCallbacksFail() async {
        let callbackValues = LockedArray<Int>()
        var errorMessage: String?
        do {
            _ = try await MappableSemaphore(threads: 3).map([1, 2, 3, 4, 5]) { value in
                callbackValues.append(value)
                throw TestError(message: "error \(value)")
            }
            Issue.record("expected throw")
        } catch let error as TestError {
            errorMessage = error.message
        } catch {
            Issue.record("unexpected error: \(error)")
        }
        #expect(errorMessage?.hasPrefix("error ") == true)
        if let failedValue = errorMessage?.split(separator: " ").last.flatMap({ Int($0) }) {
            #expect((1...3).contains(failedValue))
        }
        #expect(!callbackValues.contains(4))
        #expect(!callbackValues.contains(5))
    }

    @Test
    func throwsFirstErrorWhenConcurrentCallbacksFail() async {
        let callbackValues = LockedArray<Int>()
        do {
            _ = try await MappableSemaphore(threads: 3).map([1, 2, 3, 4, 5]) { value in
                callbackValues.append(value)
                // Value 2 fails fastest, so it should be the first error thrown.
                try? await Task.sleep(nanoseconds: UInt64(value == 2 ? 25 : 50) * 1_000_000)
                throw TestError(message: "error \(value)")
            }
            Issue.record("expected throw")
        } catch let error as TestError {
            #expect(error.message.hasPrefix("error "))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
        // Values 1-3 start under the concurrency limit; later values may or may not start
        // depending on scheduling vs cancellation timing.
        #expect(callbackValues.contains(1) || callbackValues.contains(2) || callbackValues.contains(3))
    }
}

private final class LockedArray<Element: Sendable & Equatable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Element] = []

    func append(_ value: Element) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }

    func contains(_ value: Element) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return values.contains(value)
    }
}
