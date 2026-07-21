import Foundation

/// Centralized one-shot and delayed task scheduling.
public final class IgirTimer: @unchecked Sendable {
    private static let timersLock = NSLock()
    private static var timerInstances = [ObjectIdentifier: IgirTimer]()

    private var task: Task<Void, Never>?
    private var isCancelled = false

    private init() {}

    public static func setTimeout(
        _ runnable: @escaping @Sendable () -> Void,
        timeoutMillis: UInt64
    ) -> IgirTimer {
        let timer = IgirTimer()
        timersLock.lock()
        timerInstances[ObjectIdentifier(timer)] = timer
        timersLock.unlock()
        timer.task = Task.detached {
            try? await Task.sleep(nanoseconds: timeoutMillis * 1_000_000)
            timersLock.lock()
            let cancelled = timer.isCancelled
            timerInstances.removeValue(forKey: ObjectIdentifier(timer))
            timersLock.unlock()
            guard !cancelled else { return }
            runnable()
        }
        return timer
    }

    public static func setInterval(
        _ runnable: @escaping @Sendable () -> Void,
        timeoutMillis: UInt64
    ) -> IgirTimer {
        setTimeout(runnable, timeoutMillis: timeoutMillis)
    }

    public static func cancelAll() {
        timersLock.lock()
        let pending = Array(timerInstances.values)
        timerInstances.removeAll()
        for timer in pending {
            timer.isCancelled = true
            timer.task?.cancel()
        }
        timersLock.unlock()
    }

    public func cancel() {
        Self.timersLock.lock()
        isCancelled = true
        task?.cancel()
        Self.timerInstances.removeValue(forKey: ObjectIdentifier(self))
        Self.timersLock.unlock()
    }
}

public typealias Timer = IgirTimer
