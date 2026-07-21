import Foundation

public final class Part: Codable, @unchecked Sendable {
    public let dataarea: [DataArea]

    enum CodingKeys: String, CodingKey { case dataarea }

    public init(dataarea: [DataArea]) { self.dataarea = dataarea }

    public func getDataAreas() -> [DataArea] { dataarea }
}

