import Foundation

/// Parent/clone grouping container.
public final class Parent: @unchecked Sendable {
    private let parentGame: Game
    private var allGames: [Game]

    public init(_ parentGame: Game, allGames: [Game]? = nil) {
        self.parentGame = parentGame
        self.allGames = allGames ?? [parentGame]
    }

    public func getName() -> String { parentGame.getName() }
    public func getGames() -> [Game] { allGames }
    public func addChild(_ child: Game) { allGames.append(child) }
}

