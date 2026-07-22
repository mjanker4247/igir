import Foundation

public struct HeaderProps: Sendable {
    public var name: String?
    public var description: String?
    public var version: String?
    public var date: String?
    public var author: String?
    public var url: String?
    public var comment: String?
    public var clrMamePro: ClrMamePro?

    public init(
        name: String? = nil,
        description: String? = nil,
        version: String? = nil,
        date: String? = nil,
        author: String? = nil,
        url: String? = nil,
        comment: String? = nil,
        clrMamePro: ClrMamePro? = nil
    ) {
        self.name = name
        self.description = description
        self.version = version
        self.date = date
        self.author = author
        self.url = url
        self.comment = comment
        self.clrMamePro = clrMamePro
    }
}

/// DAT metadata header.
open class Header: Codable, @unchecked Sendable {
    public let name: String
    public let description: String?
    public let version: String?
    public let date: String?
    public let author: String?
    public let url: String?
    public let comment: String?
    public let clrMamePro: ClrMamePro?

    enum CodingKeys: String, CodingKey {
        case name, description, version, date, author, url, comment
        case clrMamePro = "clrmamepro"
    }

    public init(_ options: HeaderProps = HeaderProps()) {
        self.name = options.name ?? ""
        self.description = options.description
        self.version = options.version
        self.date = options.date
        self.author = options.author
        self.url = options.url
        self.comment = options.comment
        self.clrMamePro = options.clrMamePro
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        description = try container.decodeIfPresent(String.self, forKey: .description)
        version = try container.decodeIfPresent(String.self, forKey: .version)
        date = try container.decodeIfPresent(String.self, forKey: .date)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        comment = try container.decodeIfPresent(String.self, forKey: .comment)
        clrMamePro = try container.decodeIfPresent(ClrMamePro.self, forKey: .clrMamePro)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(version, forKey: .version)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(author, forKey: .author)
        try container.encodeIfPresent(url, forKey: .url)
        try container.encodeIfPresent(comment, forKey: .comment)
        try container.encodeIfPresent(clrMamePro, forKey: .clrMamePro)
    }

    public func toXmlDatObj() -> [String: String] {
        var obj: [String: String] = ["name": name]
        if let description { obj["description"] = description }
        if let version { obj["version"] = version }
        if let date { obj["date"] = date }
        if let author { obj["author"] = author }
        if let url { obj["url"] = url }
        if let comment { obj["comment"] = comment }
        return obj
    }

    public func getName() -> String { name }
    public func getDescription() -> String? { description }
    public func getVersion() -> String? { version }
    public func getComment() -> String? { comment }
    public func getClrMamePro() -> ClrMamePro? { clrMamePro }
}

