import Foundation

public struct SoftwareListsDATProps: Sendable {
    public var filePath: String?
    public var softwarelist: [SoftwareListDAT]?

    public init(filePath: String? = nil, softwarelist: [SoftwareListDAT]? = nil) {
        self.filePath = filePath
        self.softwarelist = softwarelist
    }
}

public final class SoftwareListsDAT: DATBase, @unchecked Sendable {
    public let softwarelist: [SoftwareListDAT]?

    public init(_ props: SoftwareListsDATProps = SoftwareListsDATProps()) {
        self.softwarelist = props.softwarelist
        super.init(DATProps(filePath: props.filePath))
        generateGameNamesToParents()
    }

    public static func fromObject(_ obj: [String: Any], props: DATProps = DATProps()) -> SoftwareListsDAT {
        let lists = DATObjectDecode.coerceArray(obj["softwarelist"]).compactMap { item -> SoftwareListDAT? in
            guard let dict = item as? [String: Any] else { return nil }
            return SoftwareListDAT.fromObject(dict, props: DATProps(filePath: props.filePath))
        }
        return SoftwareListsDAT(SoftwareListsDATProps(
            filePath: props.filePath,
            softwarelist: lists.isEmpty ? nil : lists
        )).generateGameNamesToParents()
    }

    public override func getHeader() -> Header {
        let lists = getSoftwareLists()
        return Header(HeaderProps(
            name: lists.map { $0.getName() }.joined(separator: ", "),
            description: lists.compactMap { $0.getDescription() }.joined(separator: ", ")
        ))
    }

    private func getSoftwareLists() -> [SoftwareListDAT] { softwarelist ?? [] }

    public override func getGames() -> [Game] {
        getSoftwareLists().flatMap { $0.getGames() }
    }

    public override func isMame() -> Bool { true }

    public override func withGames(_ games: [Game]) -> any DAT {
        SoftwareListDAT(SoftwareListDATProps(filePath: filePath, software: games.compactMap { $0 as? Software }))
    }
}

