import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum ConsoleUtil {
    /// Returns terminal width, or 65536 when output is not a TTY.
    public static func consoleWidth() -> Int {
        guard isatty(STDOUT_FILENO) != 0 else {
            return 65_536
        }
        var size = winsize()
        if ioctl(STDOUT_FILENO, UInt(TIOCGWINSZ), &size) == 0, size.ws_col > 0 {
            return Int(size.ws_col)
        }
        if let columns = ProcessInfo.processInfo.environment["COLUMNS"], let width = Int(columns) {
            return width
        }
        return 80
    }
}

#if canImport(Glibc)
private let TIOCGWINSZ: UInt = 0x5413
#endif
