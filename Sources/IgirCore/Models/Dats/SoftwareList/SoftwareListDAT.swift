import Foundation

public struct SoftwareListDATProps: Sendable {
    public var filePath: String?
    public var name: String?
    public var description: String?
    public var software: [Software]?

    public init(
        filePath: String? = nil,
        name: String? = nil,
        description: String? = nil,
        software: [Software]? = nil
    ) {
        self.filePath = filePath
        self.name = name
        self.description = description
        self.software = software
    }
}

public final class SoftwareListDAT: DATBase, @unchecked Sendable {
    public let name: String?
    public let description: String?
    public let software: [Software]?

    public init(_ props: SoftwareListDATProps = SoftwareListDATProps()) {
        self.name = props.name
        self.description = props.description
        self.software = props.software
        super.init(DATProps(filePath: props.filePath))
        generateGameNamesToParents()
    }

    public static func fromObject(_ obj: [String: Any], props: DATProps = DATProps()) -> SoftwareListDAT {
        let name = obj["name"] as? String
        let description = obj["description"] as? String
        let software = DATObjectDecode.decodeArray(Software.self, from: obj["software"])
        return SoftwareListDAT(SoftwareListDATProps(
            filePath: props.filePath,
            name: name,
            description: description,
            software: software.isEmpty ? nil : software
        )).generateGameNamesToParents()
    }

    public func getName() -> String { name ?? "" }
    public func getDescription() -> String? { description }

    public override func getHeader() -> Header {
        Header(HeaderProps(name: name, description: description))
    }

    public override func getGames() -> [Game] { software ?? [] }

    public override func isMame() -> Bool { true }

    public override func withGames(_ games: [Game]) -> any DAT {
        SoftwareListDAT(SoftwareListDATProps(
            filePath: filePath,
            name: name,
            description: description,
            software: games.compactMap { $0 as? Software }
        ))
    }
}

