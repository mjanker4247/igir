import Foundation

/// Merge multi-disc games in a DAT into one game.
public final class DatDiscMerger: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatDiscMerger.self))
    }

    public func merge(_ dat: any DAT) -> any DAT {
        guard options.getMergeDiscs() else {
            prefixedLogger.trace("\(dat.getName()): not merging discs")
            return dat
        }

        guard !dat.getGames().isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no games to merge")
            return dat
        }

        prefixedLogger.trace(
            "\(dat.getName()): merging \(IntlUtil.toLocaleString(dat.getGames().count)) game\(dat.getGames().count == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.datMergeSplit)
        progressBar.resetProgress(dat.getGames().count)

        let groupedGames = groupGames(dat.getGames())
        let newDat = dat.withGames(groupedGames)
        prefixedLogger.trace(
            "\(newDat.getName()): merged to \(IntlUtil.toLocaleString(newDat.getGames().count)) game\(newDat.getGames().count == 1 ? "" : "s")"
        )
        prefixedLogger.trace("\(newDat.getName()): done merging")
        return newDat
    }

    private func groupGames(_ games: [Game]) -> [Game] {
        let gameNamesToGames = GameGrouper.groupMultiDiscGames(games) { $0.getName() }

        return gameNamesToGames.flatMap { gameName, grouped -> [Game] in
            if grouped.count == 1 {
                return grouped
            }

            let roms = grouped.flatMap { $0.getRoms() }
            var romNamesToCount: [String: Int] = [:]
            for rom in roms {
                romNamesToCount[rom.getName(), default: 0] += 1
            }
            let duplicateRomNames = romNamesToCount
                .filter { $0.value > 1 }
                .map(\.key)
                .sorted { $0.localizedCompare($1) == .orderedAscending }

            let subGames: [Game]
            if duplicateRomNames.count > 1 {
                subGames = grouped.map { game in
                    game.withProps(GameProps(
                        roms: game.getRoms().map { rom in
                            rom.withName((game.getName() as NSString).appendingPathComponent(rom.getName()))
                        }
                    ))
                }
            } else {
                subGames = grouped
            }

            return [MergedDiscGame(MergedDiscGameProps(base: GameProps(name: gameName), subGames: subGames))]
        }
    }
}
