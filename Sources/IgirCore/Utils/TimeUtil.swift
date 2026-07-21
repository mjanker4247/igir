import Foundation

/// Monotonic elapsed-time helpers backed by `ContinuousClock`.
public enum TimeUtil {
    private static let processStart = ContinuousClock.now

    /// Returns elapsed milliseconds since process start, or since an optional prior reading.
    public static func hrtimeMillis(_ anchorMs: UInt64? = nil) -> UInt64 {
        let current = millisSinceStart()
        if let anchorMs {
            return current &- anchorMs
        }
        return current
    }

    private static func millisSinceStart() -> UInt64 {
        let duration = ContinuousClock.now - processStart
        let seconds = UInt64(clamping: duration.components.seconds)
        let millis = UInt64(clamping: duration.components.attoseconds / 1_000_000_000_000_000)
        return seconds &* 1000 &+ millis
    }
}
