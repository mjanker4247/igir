import Foundation

public final class DataArea: Codable, @unchecked Sendable {
    public let rom: [ROM]

    enum CodingKeys: String, CodingKey { case rom }

    public init(rom: [ROM]) { self.rom = rom }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rom = try container.decodeIfPresent([ROM].self, forKey: .rom) ?? []
    }

    public func getRoms() -> [ROM] { rom }
}

