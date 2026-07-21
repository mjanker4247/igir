import Foundation

public final class Software: Game, @unchecked Sendable {
    public let part: [Part]

    enum CodingKeys: String, CodingKey { case part }

    public init(part: [Part]) {
        self.part = part
        super.init(GameProps())
    }

    public override func getRoms() -> [ROM] {
        part.flatMap { $0.getDataAreas() }.flatMap { $0.getRoms() }
    }
}

