import Foundation

public typealias ConsoleTokenValues = [String: String]

/// Console metadata: DAT regex, extensions, output token replacements.
public struct ConsoleTokens: Sendable {
    private let datRegex: NSRegularExpression
    private let extensions: [String]
    private let tokens: ConsoleTokenValues

    public init(datRegex: NSRegularExpression, extensions: [String], tokens: ConsoleTokenValues) {
        self.datRegex = datRegex
        self.extensions = extensions
        self.tokens = tokens
    }

    public func getDatRegex() -> NSRegularExpression { datRegex }
    public func getExtensions() -> [String] { extensions }
    public func getTokens() -> ConsoleTokenValues { tokens }
}

