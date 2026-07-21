import Foundation

public struct DATObjectProps: Codable, Sendable {
    public var datafile: [String: AnyCodable]?
    public var mame: [String: AnyCodable]?
    public var softwarelists: SoftwareListsWrapper?
    public var softwarelist: [String: AnyCodable]?

    enum CodingKeys: String, CodingKey {
        case datafile, mame, softwarelists, softwarelist
    }
}

public struct SoftwareListsWrapper: Codable, Sendable {
    public var softwarelist: AnyCodable?
}

/// XML parsing helpers for DAT files.
public enum DATObject {
    public static func fromXmlString(_ xmlContents: String) throws -> DATObjectProps {
        let parsed = try XMLParserService.parse(xmlContents)
        // Stub: XML → DATObject decoding is not implemented yet.
        return DATObjectProps()
    }
}

/// Type-erased Codable helper for XML object trees.
public struct AnyCodable: Codable, Sendable {
    public init() {}
    public init(from decoder: Decoder) throws {}
    public func encode(to encoder: Encoder) throws {}
}

