import Foundation

/// One-shot delayed work scheduled with Swift concurrency (`Task.sleep`).
///
/// Named `IgirTimer` to avoid colliding with `Foundation.Timer`.
public final class IgirTimer: @unchecked Sendable {
    private static let timersLock = NSLock()
    private static var timerInstances = [ObjectIdentifier: IgirTimer]()

    private var task: Task<Void, Never>?
    private var isCancelled = false

    private init() {}

    @discardableResult
    public static func setTimeout(
        _ runnable: @escaping @Sendable () -> Void,
        timeoutMillis: UInt64
    ) -> IgirTimer {
        let timer = IgirTimer()
        withTimersLock {
            timerInstances[ObjectIdentifier(timer)] = timer
        }
        timer.task = Task.detached {
            try? await Task.sleep(nanoseconds: timeoutMillis * 1_000_000)
            let cancelled = withTimersLock { () -> Bool in
                let cancelled = timer.isCancelled
                timerInstances.removeValue(forKey: ObjectIdentifier(timer))
                return cancelled
            }
            guard !cancelled, !Task.isCancelled else { return }
            runnable()
        }
        return timer
    }

    public static func cancelAll() {
        let pending = withTimersLock { () -> [IgirTimer] in
            let pending = Array(timerInstances.values)
            timerInstances.removeAll()
            return pending
        }
        for timer in pending {
            timer.isCancelled = true
            timer.task?.cancel()
        }
    }

    public func cancel() {
        Self.withTimersLock {
            isCancelled = true
            task?.cancel()
            Self.timerInstances.removeValue(forKey: ObjectIdentifier(self))
        }
    }

    @discardableResult
    private static func withTimersLock<T>(_ body: () throws -> T) rethrows -> T {
        timersLock.lock()
        defer { timersLock.unlock() }
        return try body()
    }
}
