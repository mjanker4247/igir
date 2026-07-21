import Foundation
import IgirCore
import Testing

@Suite("IgirTimer.setTimeout", .serialized)
struct TimerTests {
    @Test
    func setTimeoutResolves() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            _ = IgirTimer.setTimeout({ continuation.resume() }, timeoutMillis: 100)
        }
    }

    @Test
    func cancelAllPreventsFiring() async {
        let box = LockedBox(false)
        _ = IgirTimer.setTimeout({ box.value = true }, timeoutMillis: 1000)
        IgirTimer.cancelAll()
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(box.value == false)
    }

    @Test
    func cancelPreventsFiring() async {
        let box = LockedBox(false)
        let timer = IgirTimer.setTimeout({ box.value = true }, timeoutMillis: 1000)
        timer.cancel()
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(box.value == false)
    }
}

private final class LockedBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T

    init(_ value: T) {
        self._value = value
    }

    var value: T {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _value
        }
        set {
            lock.lock()
            _value = newValue
            lock.unlock()
        }
    }
}
