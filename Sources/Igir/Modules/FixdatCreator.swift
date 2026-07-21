import Foundation

/// Create a fixdat containing every game with at least one ROM that was not found.
public final class FixdatCreator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: FixdatCreator.self))
    }

    public func create(originalDat: DAT, candidates: [WriteCandidate]) async throws -> String? {
        guard options.shouldFixdat() else { return nil }

        prefixedLogger.trace("\(originalDat.getName()): generating a fixdat")
        await progressBar.setSymbol(.writing)
        await progressBar.resetProgress(1)

        let writtenRomHashCodes = Set(
            candidates
                .flatMap { $0.getRomsWithFiles() }
                .map { $0.getRom().hashCode() }
        )

        let gamesWithMissingRoms = originalDat.getGames().filter { game in
            game.getRoms().contains { !writtenRomHashCodes.contains($0.hashCode()) }
        }

        guard !gamesWithMissingRoms.isEmpty else {
            prefixedLogger.debug("\(originalDat.getName()): not creating a fixdat, all games were found")
            return nil
        }

        let fixdatDir = options.getFixdatOutput()
        if !(await FsUtil.exists(fixdatDir)) {
            try await FsUtil.mkdir(fixdatDir, recursive: true)
        }

        let header = IgirHeader(type: "fixdat", dat: originalDat, options: options)
        let fixdat = LogiqxDAT(header: header, games: gamesWithMissingRoms)
        let fixdatContents = fixdat.toXmlDat()
        let fixdatPath = (fixdatDir as NSString).appendingPathComponent(fixdat.getFilename())
        prefixedLogger.info("\(originalDat.getName()): writing fixdat to '\(fixdatPath)'")
        try await FsUtil.writeFile(fixdatPath, contents: fixdatContents)
        prefixedLogger.trace("\(originalDat.getName()): done generating a fixdat")
        return fixdatPath
    }
}
