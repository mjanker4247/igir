import Foundation
import IgirCore

/// In-memory non-TTY stream for Logger/Terminal tests (replaces Node LoggerSpy/TerminalSpy).
final class CapturingTerminalStream: TerminalOutputStream, @unchecked Sendable {
    let isInteractive: Bool
    let columns: Int
    let rows: Int
    private let lock = NSLock()
    private var buffer = ""

    init(isInteractive: Bool = false, columns: Int = 65_536, rows: Int = 65_536) {
        self.isInteractive = isInteractive
        self.columns = columns
        self.rows = rows
    }

    func write(_ string: String) {
        lock.lock()
        defer { lock.unlock() }
        buffer += string
    }

    func moveCursor(dx: Int, dy: Int) {}
    func cursorTo(column: Int) {}
    func clearScreenDown() {}
    func clearLine(direction: Int) {}

    func output() -> String {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        buffer = ""
    }
}

enum LoggerTestHelpers {
    static func levelsAbove(_ logLevel: LogLevel) -> [LogLevel] {
        LogLevel.allCases.filter { $0 > logLevel }
    }

    static func levelsAtOrBelow(_ logLevel: LogLevel) -> [LogLevel] {
        LogLevel.allCases.filter { $0 <= logLevel }
    }

    static func makeLogger(logLevel: LogLevel) -> (Logger, CapturingTerminalStream) {
        let stream = CapturingTerminalStream()
        let logger = Logger(terminal: Terminal(stream: stream))
        logger.setLogLevel(logLevel)
        return (logger, stream)
    }
}

extension LogLevel: CaseIterable {
    public static var allCases: [LogLevel] {
        [.trace, .debug, .info, .warn, .error, .notice, .always, .never]
    }
}
