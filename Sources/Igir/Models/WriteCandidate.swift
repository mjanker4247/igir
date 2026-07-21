import Foundation

/// A complete game with every ROM matched to input/output files.
public struct WriteCandidate: Sendable {
    public let game: Game
    public let romsWithFiles: [ROMWithFiles]

    public init(game: Game, romsWithFiles: [ROMWithFiles]) {
        self.game = game
        self.romsWithFiles = romsWithFiles
    }

    public func getGame() -> Game { game }
    public func getRomsWithFiles() -> [ROMWithFiles] { romsWithFiles }
    public func getName() -> String { game.getName() }

    public func isPatched() -> Bool {
        romsWithFiles.contains { $0.getInputFile().getPatch() != nil }
    }

    public func canWrite() -> Bool {
        romsWithFiles.allSatisfy { $0.getInputFile().getCanBeCandidateInput() }
    }

    public func withGame(_ game: Game) -> WriteCandidate {
        WriteCandidate(game: game, romsWithFiles: romsWithFiles)
    }

    public func withRomsWithFiles(_ romsWithFiles: [ROMWithFiles]) -> WriteCandidate {
        if romsWithFiles.count == self.romsWithFiles.count,
           zip(romsWithFiles, self.romsWithFiles).allSatisfy({ $0.0.hashCode() == $0.1.hashCode() }) {
            return self
        }
        return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
    }

    public func hashCode() -> String {
        let parts = romsWithFiles.map { $0.hashCode() }.sorted()
        return "\(game.hashCode())|\(parts.joined(separator: ","))"
    }

    public func getOutputFilePaths() -> [String] {
        Array(Set(romsWithFiles.map { $0.getOutputFile().getFilePath() })).sorted()
    }
}

extension WriteCandidate: WriteCandidateProtocol {}

