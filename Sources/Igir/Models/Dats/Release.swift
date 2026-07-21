import Foundation

/// A region release of a game.
public struct Release: Codable, Sendable, Equatable {
    public let name: String
    public let region: String
    public let language: String?

    enum CodingKeys: String, CodingKey {
        case name, region, language
    }

    public init(name: String, region: String, language: String? = nil) {
        self.name = name
        self.region = region
        self.language = language
    }

    public func toXmlDatObj() -> [String: Any] {
        var attrs: [String: Any] = ["name": name, "region": region]
        if let language { attrs["language"] = language }
        return ["$": attrs]
    }

    public func getName() -> String { name }
    public func getRegion() -> String { region.uppercased() }
    public func getLanguage() -> String? { language }
}

