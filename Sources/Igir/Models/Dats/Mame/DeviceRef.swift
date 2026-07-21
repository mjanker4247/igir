import Foundation

/// Reference to a MAME device game.
public struct DeviceRef: Codable, Sendable, Equatable {
    public let name: String

    enum CodingKeys: String, CodingKey { case name }

    public init(name: String) { self.name = name }
    public func getName() -> String { name }
}

