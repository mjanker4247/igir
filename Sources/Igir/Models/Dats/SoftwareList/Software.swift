import Foundation

public final class Software: Game, @unchecked Sendable {
    public let part: [Part]

    enum CodingKeys: String, CodingKey { case part }

    public init(part: [Part]) {
        self.part = part
        super.init(GameProps())
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.part = try container.decodeIfPresent([Part].self, forKey: .part) ?? []
        try super.init(from: decoder)
    }

    public override func getRoms() -> [ROM] {
        part.flatMap { $0.getDataAreas() }.flatMap { $0.getRoms() }
    }
}

