import Foundation

/// Thin wrapper around Logger that stamps every message with a fixed prefix.
public final class PrefixedLogger: @unchecked Sendable {
    private let logger: Logger
    private let prefix: String

    public init(logger: Logger, prefix: String) {
        self.logger = logger
        self.prefix = prefix
    }

    public func trace(_ message: Any = "") { logger.trace(message, prefix: prefix) }
    public func debug(_ message: Any = "") { logger.debug(message, prefix: prefix) }
    public func info(_ message: Any = "") { logger.info(message, prefix: prefix) }
    public func warn(_ message: Any = "") { logger.warn(message, prefix: prefix) }
    public func error(_ message: Any = "") { logger.error(message, prefix: prefix) }
}
