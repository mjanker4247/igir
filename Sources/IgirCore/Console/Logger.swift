import Foundation

/// Formats and filters messages by log level, teeing to an optional log file.
public final class Logger: @unchecked Sendable {
    private let terminal: Terminal
    private let lock = NSLock()
    private var logLevel: LogLevel = .trace
    private var logFileURL: URL?
    private var lastPrintedFrozen = false

    public init(terminal: Terminal) {
        self.terminal = terminal
    }

    public func getLogLevel() -> LogLevel {
        lock.lock()
        defer { lock.unlock() }
        return logLevel
    }

    public func setLogLevel(_ logLevel: LogLevel) {
        lock.lock()
        defer { lock.unlock() }
        self.logLevel = logLevel
    }

    public func child(_ prefix: String) -> PrefixedLogger {
        PrefixedLogger(logger: self, prefix: prefix)
    }

    public func openLogFile(_ logFile: String) {
        lock.lock()
        defer { lock.unlock() }
        logFileURL = URL(fileURLWithPath: logFile)
    }

    private func closeLogFile() {
        lock.lock()
        defer { lock.unlock() }
        logFileURL = nil
    }

    @discardableResult
    public func printFrozenBar(_ message: Any = "", prefix: String? = nil) -> Bool {
        write(.always, message, prefix: prefix, isFrozen: true)
    }

    public func newLine() {
        write(.always, "")
    }

    public func trace(_ message: Any = "", prefix: String? = nil) { write(.trace, message, prefix: prefix) }
    public func debug(_ message: Any = "", prefix: String? = nil) { write(.debug, message, prefix: prefix) }
    public func info(_ message: Any = "", prefix: String? = nil) { write(.info, message, prefix: prefix) }
    public func warn(_ message: Any = "", prefix: String? = nil) { write(.warn, message, prefix: prefix) }
    public func error(_ message: Any = "", prefix: String? = nil) { write(.error, message, prefix: prefix) }
    public func notice(_ message: Any = "", prefix: String? = nil) { write(.notice, message, prefix: prefix) }

    @discardableResult
    private func write(_ messageLogLevel: LogLevel, _ message: Any, prefix: String? = nil, isFrozen: Bool = false) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        let willPrint = logLevel <= messageLogLevel
        if !willPrint && logFileURL == nil { return false }

        var messageString = String(describing: message)

        if lastPrintedFrozen {
            if isFrozen {
                messageString = messageString.replacingOccurrences(of: #"^\n+"#, with: "", options: .regularExpression)
            } else {
                messageString = "\n\(messageString)"
            }
        }

        if willPrint {
            lastPrintedFrozen = isFrozen
        }

        if let logFileURL {
            let formattedMessage = stripAnsi(
                Self.formatMessage(currentLogLevel: .trace, messageLogLevel: messageLogLevel, message: messageString, prefix: prefix)
            )
            if !formattedMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let line = "\(formattedMessage)\n"
                if FileManager.default.fileExists(atPath: logFileURL.path) {
                    if let handle = try? FileHandle(forWritingTo: logFileURL) {
                        defer { try? handle.close() }
                        _ = try? handle.seekToEnd()
                        if let data = line.data(using: .utf8) { try? handle.write(contentsOf: data) }
                    }
                } else {
                    try? line.write(to: logFileURL, atomically: true, encoding: .utf8)
                }
            }
        }

        guard willPrint else { return false }

        terminal.writeLine(
            Self.formatMessage(currentLogLevel: logLevel, messageLogLevel: messageLogLevel, message: messageString, prefix: prefix)
        )
        return true
    }

    private static func formatMessage(
        currentLogLevel: LogLevel,
        messageLogLevel: LogLevel,
        message: String,
        prefix: String?
    ) -> String {
        if messageLogLevel >= .always {
            return message
        }

        let color: (String) -> String = switch messageLogLevel {
        case .trace: { AnsiColor.wrap(AnsiColor.grey, $0) }
        case .debug: { AnsiColor.wrap(AnsiColor.magenta, $0) }
        case .info: { AnsiColor.wrap(AnsiColor.cyan, $0) }
        case .warn: { AnsiColor.wrap(AnsiColor.yellow, $0) }
        case .error: { AnsiColor.wrap(AnsiColor.red, $0) }
        case .notice: { AnsiColor.wrap(AnsiColor.underline, $0) }
        default: { $0 }
        }

        let loggerTime = currentLogLevel <= .trace ? "[\(DateUtil.format("HH:mm:ss.SSS"))] " : ""
        let levelPrefix = "\(color(messageLogLevel.name)): "
        let loggerPrefix = currentLogLevel <= .trace && prefix != nil ? AnsiColor.wrap(AnsiColor.dim, "\(prefix!): ") : ""

        return message
            .replacingOccurrences(of: "Error: ", with: "")
            .replacingOccurrences(of: #"(\r?\n)(\r?\n)+"#, with: "$1", options: .regularExpression)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return trimmed.isEmpty ? String(line) : loggerTime + levelPrefix + loggerPrefix + line
            }
            .joined(separator: "\n")
    }

    public func printHeader() {
        let logoLines = [
            "  @@@@@@   @@@@@@     @@@@@@    @@@@@@@@",
            "@@      @@  @@      @@      @@         @@",
            "@@      @@  @@      @@      @@         @@",
            "  @@@@@@   @@         @@@@@@   @@@@@@@@@",
            "         @@@     @@@@        @@@",
            "    @@   @@        @@   @@   @@       @@",
            "    @@   @@        @@   @@   @@       @@",
            "    @@   @@@@@@@@@@@@   @@   @@       @@",
        ]
        var logoSplit = logoLines

        let midLine = min(Int(ceil(Double(logoSplit.count) / 2)), logoSplit.count - 1)
        let maxLineLen = logoSplit.map(\.count).max() ?? 0
        logoSplit[midLine - 2] = logoSplit[midLine - 2].padding(toLength: maxLineLen, withPad: " ", startingAt: 0) + "   ROM collection manager"
        logoSplit[midLine - 1] = logoSplit[midLine - 1].padding(toLength: maxLineLen, withPad: " ", startingAt: 0) + "   \(PackageInfo.homepage)"
        let runtime = "Swift \(PackageInfo.version)"
        logoSplit[midLine + 1] = logoSplit[midLine + 1].padding(toLength: maxLineLen, withPad: " ", startingAt: 0)
            + "   v\(PackageInfo.version) \(AnsiColor.wrap(AnsiColor.dim, "(\(runtime))"))"

        write(.always, "\(logoSplit.joined(separator: "\n"))\n")
    }

    /// Print a colorized ArgumentParser help string.
    public func colorizeHelp(_ help: String) {
        var colored = help
        colored = colored.replacingOccurrences(
            of: #"^(Usage:.+)"#,
            with: AnsiColor.wrap(AnsiColor.bold, "$1"),
            options: .regularExpression
        )
        colored = colored.replacingOccurrences(of: #"(\[commands\.*\])"#, with: AnsiColor.wrap(AnsiColor.magenta, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(
            of: "(\(PackageInfo.name)) (( ?[a-z0-9])+)",
            with: "\(PackageInfo.name) \(AnsiColor.wrap(AnsiColor.magenta, "$2"))",
            options: .regularExpression
        )
        colored = colored.replacingOccurrences(of: #"(\[options\.*\])"#, with: AnsiColor.wrap(AnsiColor.cyan, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(
            of: #"([^a-zA-Z0-9-])(-[a-zA-Z0-9]([a-zA-Z0-9]|\n[ \t]*)*)"#,
            with: "$1\(AnsiColor.wrap(AnsiColor.cyanBright, "$2"))",
            options: .regularExpression
        )
        colored = colored.replacingOccurrences(of: #"(\[(array|boolean|count|number|string)\])"#, with: AnsiColor.wrap(AnsiColor.grey, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(of: #"(\[default: [^[\]]+\])"#, with: AnsiColor.wrap(AnsiColor.green, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(of: #"(\[required\])"#, with: AnsiColor.wrap(AnsiColor.red, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(of: #"(\{[a-zA-Z]+\})"#, with: AnsiColor.wrap(AnsiColor.yellow, "$1"), options: .regularExpression)
        colored = colored.replacingOccurrences(of: " \(PackageInfo.name) ", with: " \(AnsiColor.wrap(AnsiColor.blueBright, PackageInfo.name)) ")
        write(.always, colored)
    }
}

public let logger = Logger(terminal: terminal)
