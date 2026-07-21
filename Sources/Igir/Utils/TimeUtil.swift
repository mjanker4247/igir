import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum TimeUtil {
    private static let processStartMillis: UInt64 = monotonicMillis()

    /// Returns elapsed milliseconds since an optional anchor, matching Node's `process.hrtime`.
    public static func hrtimeMillis(_ anchorMs: UInt64? = nil) -> UInt64 {
        let current = monotonicMillis()
        if let anchorMs {
            return current &- anchorMs
        }
        return current
    }

    private static func monotonicMillis() -> UInt64 {
        var info = timespec()
        clock_gettime(CLOCK_MONOTONIC, &info)
        return UInt64(info.tv_sec) * 1000 + UInt64(info.tv_nsec) / 1_000_000
    }
}
