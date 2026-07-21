import Foundation

/// An error thrown by app code due to expected reasons such as invalid inputs.
public struct IgirException: Error, CustomStringConvertible, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var description: String { message }

    public var localizedDescription: String { message }
}
