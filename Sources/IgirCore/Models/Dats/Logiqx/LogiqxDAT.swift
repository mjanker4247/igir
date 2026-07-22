import Foundation

public struct LogiqxDATProps: Sendable {
    public var filePath: String?
    public var header: Header?
    public var games: [Game]?
    public var machine: [Game]?

    public init(
        filePath: String? = nil,
        header: Header? = nil,
        games: [Game]? = nil,
        machine: [Game]? = nil
    ) {
        self.filePath = filePath
        self.header = header
        self.games = games
        self.machine = machine
    }
}

public final class LogiqxDAT: DATBase, @unchecked Sendable {
    public let header: Header?
    public let game: [Game]?
    public let machine: [Game]?

    public init(_ props: LogiqxDATProps = LogiqxDATProps()) {
        self.header = props.header
        self.game = props.games
        self.machine = props.machine
        super.init(DATProps(filePath: props.filePath))
        generateGameNamesToParents()
    }

    public static func fromObject(_ obj: [String: Any], props: DATProps = DATProps()) -> LogiqxDAT {
        let header = DATObjectDecode.decode(Header.self, from: obj["header"])
        let games = DATObjectDecode.decodeArray(Game.self, from: obj["game"])
        let machines = DATObjectDecode.decodeArray(Game.self, from: obj["machine"])
        return LogiqxDAT(LogiqxDATProps(
            filePath: props.filePath,
            header: header,
            games: games.isEmpty ? nil : games,
            machine: machines.isEmpty ? nil : machines
        )).generateGameNamesToParents()
    }

    public override func getHeader() -> Header { header ?? Header() }

    public override func getGames() -> [Game] {
        if let game, !game.isEmpty { return game }
        if let machine, !machine.isEmpty { return machine }
        return []
    }

    public override func isMame() -> Bool {
        if let machine, !machine.isEmpty { return true }
        return machine != nil
    }

    public override func withGames(_ games: [Game]) -> any DAT {
        isMame()
            ? LogiqxDAT(LogiqxDATProps(filePath: filePath, header: header, machine: games))
            : LogiqxDAT(LogiqxDATProps(filePath: filePath, header: header, games: games))
    }
}

