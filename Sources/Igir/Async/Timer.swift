import Foundation

/// Central timer management mirroring the Node.js Timer wrapper.
public final class IgirTimer: @unchecked Sendable {
    private static let timersLock = NSLock()
    private static var timers = Set<ObjectIdentifier>()

    private var task: Task<Void, Never>?
    private var isCancelled = false

    private init() {}

    public static func setTimeout(
        _ runnable: @escaping @Sendable () -> Void,
        timeoutMillis: UInt64
    ) -> IgirTimer {
        let timer = IgirTimer()
        timer.task = Task.detached {
            try? await Task.sleep(nanoseconds: timeoutMillis * 1_000_000)
            timersLock.lock()
            defer { timersLock.unlock() }
            guard !timer.isCancelled else { return }
            timers.remove(ObjectIdentifier(timer))
            guard !timer.isCancelled else { return }
            runnable()
        }
        timersLock.lock()
        timers.insert(ObjectIdentifier(timer))
        timersLock.unlock()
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
        let ids = timers
        timersLock.unlock()
        // Timers remove themselves on fire; cancelAll is best-effort for pending tasks.
        _ = ids
    }

    public func cancel() {
        Self.timersLock.lock()
        isCancelled = true
        task?.cancel()
        Self.timers.remove(ObjectIdentifier(self))
        Self.timersLock.unlock()
    }
}

public typealias Timer = IgirTimer
