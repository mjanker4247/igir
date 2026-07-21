import Foundation

public enum LogLevel: Int, Sendable, Comparable {
    case trace = 1
    case debug = 2
    case info = 3
    case warn = 4
    case error = 5
    case notice = 6
    case always = 7
    case never = 8

    public static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var name: String {
        switch self {
        case .trace: "TRACE"
        case .debug: "DEBUG"
        case .info: "INFO"
        case .warn: "WARN"
        case .error: "ERROR"
        case .notice: "NOTICE"
        case .always: "ALWAYS"
        case .never: "NEVER"
        }
    }
}
