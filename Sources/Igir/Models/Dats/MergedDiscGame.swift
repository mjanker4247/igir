import Foundation

public struct MergedDiscGameProps: Sendable {
    public var base: GameProps
    public var subGames: [Game]
}

public final class MergedDiscGame: Game, @unchecked Sendable {
    private let subGames: [Game]

    public init(_ props: MergedDiscGameProps) {
        var base = props.base
        base.roms = props.subGames.flatMap { $0.getRoms() }
        self.subGames = props.subGames
        super.init(base)
    }

    public required init(from decoder: Decoder) throws {
        self.subGames = []
        try super.init(from: decoder)
    }

    public func getSubGames() -> [Game] { subGames }

    public override func withProps(_ props: GameProps) -> Game {
        MergedDiscGame(MergedDiscGameProps(base: props, subGames: subGames))
    }
}

