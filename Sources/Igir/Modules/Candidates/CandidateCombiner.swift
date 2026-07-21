import Foundation

/// Combine every WriteCandidate for a DAT into a single WriteCandidate when `--zip-dat-name` is set.
public final class CandidateCombiner: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateCombiner.self))
    }

    public func combine(dat: any DAT, candidates: [WriteCandidate]) async -> [WriteCandidate] {
        guard options.getZipDatName() else { return candidates }
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to combine")
            return candidates
        }

        prefixedLogger.trace("\(dat.getName()): generating consolidated candidate")
        progressBar.setSymbol(ProgressBarSymbol.candidateCombining)
        progressBar.resetProgress(candidates.count)

        let game = Self.buildGame(dat: dat, candidates: candidates)
        return [Self.buildCombinedCandidate(dat: dat, game: game, candidates: candidates)]
    }

    private static func buildGame(dat: DAT, candidates: [WriteCandidate]) -> Game {
        let roms = candidates.flatMap { $0.getRomsWithFiles().map { $0.getRom() } }
        var uniqueByName: [String: ROM] = [:]
        for rom in roms {
            uniqueByName[rom.getName()] = uniqueByName[rom.getName()] ?? rom
        }
        return Game(GameProps(name: dat.getName(), roms: Array(uniqueByName.values)))
    }

    private static func buildCombinedCandidate(
        dat: DAT,
        game: Game,
        candidates: [WriteCandidate]
    ) -> WriteCandidate {
        let romsWithFiles = candidates.flatMap { candidate in
            candidate.getRomsWithFiles().map { romWithFiles -> ROMWithFiles in
                let outputFile = romWithFiles.getOutputFile()
                guard let outputEntry = outputFile as? ArchiveEntry<Zip> else { return romWithFiles }

                let archive = outputEntry.getArchive()
                var newPath = (archive.getFilePath() as NSString).deletingLastPathComponent
                newPath = (newPath as NSString).appendingPathComponent(dat.getName() + archive.getExtension())

                guard var newEntry = outputEntry.withFilePath(newPath) as? ArchiveEntry<Zip> else { return romWithFiles }
                if candidate.getGame().getRoms().count > 1 {
                    let entryPath = (candidate.getGame().getName() as NSString).appendingPathComponent(newEntry.getEntryPath())
                    newEntry = newEntry.withEntryPath(entryPath.replacingOccurrences(of: "\\", with: "/"))
                }
                return romWithFiles.withOutputFile(newEntry)
            }
        }
        return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
    }
}
