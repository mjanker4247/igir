import Foundation

public final class Part: Codable, @unchecked Sendable {
    public let dataarea: [DataArea]

    enum CodingKeys: String, CodingKey { case dataarea }

    public init(dataarea: [DataArea]) { self.dataarea = dataarea }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dataarea = try container.decodeIfPresent([DataArea].self, forKey: .dataarea) ?? []
    }

    public func getDataAreas() -> [DataArea] { dataarea }
}

