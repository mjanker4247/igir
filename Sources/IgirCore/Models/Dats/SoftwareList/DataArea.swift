import Foundation

public final class DataArea: Codable, @unchecked Sendable {
    public let rom: [ROM]

    enum CodingKeys: String, CodingKey { case rom }

    public init(rom: [ROM]) { self.rom = rom }

    public func getRoms() -> [ROM] { rom }
}

