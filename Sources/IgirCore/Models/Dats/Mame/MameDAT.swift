import Foundation

public struct MameDATProps: Sendable {
    public var filePath: String?
    public var build: String?
    public var machine: [Game]?
    public var game: [Game]?

    public init(
        filePath: String? = nil,
        build: String? = nil,
        machine: [Game]? = nil,
        game: [Game]? = nil
    ) {
        self.filePath = filePath
        self.build = build
        self.machine = machine
        self.game = game
    }
}

public final class MameDAT: DATBase, @unchecked Sendable {
    public let build: String?
    public let machine: [Game]?
    public let game: [Game]?

    public init(_ props: MameDATProps = MameDATProps()) {
        self.build = props.build
        self.machine = props.machine
        self.game = props.game
        super.init(DATProps(filePath: props.filePath))
        generateGameNamesToParents()
    }

    public static func fromObject(_ obj: [String: Any], props: DATProps = DATProps()) -> MameDAT {
        let build = obj["build"] as? String
        let machines = DATObjectDecode.decodeArray(Game.self, from: obj["machine"])
        let games = DATObjectDecode.decodeArray(Game.self, from: obj["game"])
        return MameDAT(MameDATProps(
            filePath: props.filePath,
            build: build,
            machine: machines.isEmpty ? nil : machines,
            game: games.isEmpty ? nil : games
        )).generateGameNamesToParents()
    }

    public override func getHeader() -> Header {
        Header(HeaderProps(name: build ?? "MAME"))
    }

    public override func getGames() -> [Game] {
        if let machine, !machine.isEmpty { return machine }
        if let game, !game.isEmpty { return game }
        return []
    }

    public override func isMame() -> Bool { true }

    public override func withGames(_ games: [Game]) -> any DAT {
        MameDAT(MameDATProps(filePath: filePath, build: build, machine: games, game: []))
    }
}

