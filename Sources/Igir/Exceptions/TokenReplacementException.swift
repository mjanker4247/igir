import Foundation

/// Thrown when an output token fails to be replaced.
public struct TokenReplacementException: Error, CustomStringConvertible, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var description: String { message }

    public var localizedDescription: String { message }
}
