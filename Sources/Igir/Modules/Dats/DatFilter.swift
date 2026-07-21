import Foundation

/// Apply any specified filter options to the games in a DAT.
public final class DatFilter: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatFilter.self))
    }

    /// Create a new DAT after filtering.
    public func filter(_ dat: any DAT) -> any DAT {
        guard !dat.getGames().isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no games to filter")
            return dat
        }

        prefixedLogger.trace("\(dat.getName()): filtering DAT")
        progressBar.setSymbol(ProgressBarSymbol.datFiltering)
        progressBar.resetProgress(dat.getGames().count)

        let filteredGames = dat.getParents().flatMap { parent -> [Game] in
            let games = parent.getGames().filter { filterGame($0) }
            if games.count == parent.getGames().count {
                return games
            }

            // Elect a new parent in case it was filtered out
            if games.contains(where: { $0.getName() == parent.getName() }) {
                return games
            }
            let newParent = games.first?.getName()
            return games.map { game in
                game.withProps(GameProps(
                    cloneOf: game.getName() == newParent ? nil : newParent
                ))
            }
        }
        let filteredDat = dat.withGames(filteredGames)

        if filteredGames.count == dat.getGames().count {
            prefixedLogger.trace("\(filteredDat.getName()): didn't filter out any games")
        } else {
            let size = filteredDat
                .getGames()
                .flatMap { $0.getRoms() }
                .reduce(0) { $0 + $1.getSize() }
            prefixedLogger.trace(
                "\(filteredDat.getName()): filtered to \(IntlUtil.toLocaleString(filteredGames.count))/\(IntlUtil.toLocaleString(dat.getGames().count)) game\(filteredGames.count == 1 ? "" : "s") (\(FsUtil.sizeReadable(Int64(size))))"
            )
        }

        prefixedLogger.trace("\(filteredDat.getName()): done filtering DAT")
        return filteredDat
    }

    // MARK: - Filter

    private func filterGame(_ game: Game) -> Bool {
        // If any condition evaluates to true, then the candidate will be excluded
        let exclusions: [Bool] = [
            options.getFilterRegex().map { regexes in
                !regexes.contains { Game.matches($0, in: game.getName()) }
            } ?? false,
            options.getFilterRegexExclude()?.contains { Game.matches($0, in: game.getName()) } ?? false,
            noLanguageAllowed(game),
            regionNotAllowed(game),
            options.getFilterCategoryRegex().map { regexes in
                !regexes.contains { regex in
                    game.getCategories().contains { Game.matches(regex, in: $0) }
                }
            } ?? false,
            options.getNoBios() && game.getIsBios(),
            options.getOnlyBios() && !game.getIsBios(),
            options.getNoDevice() && game.getIsDevice(),
            options.getOnlyDevice() && !game.getIsDevice(),
            options.getOnlyRetail() && !game.isRetail(),
            options.getNoUnlicensed() && game.isUnlicensed(),
            options.getOnlyUnlicensed() && !game.isUnlicensed(),
            options.getNoDebug() && game.isDebug(),
            options.getOnlyDebug() && !game.isDebug(),
            options.getNoDemo() && game.isDemo(),
            options.getOnlyDemo() && !game.isDemo(),
            options.getNoBeta() && game.isBeta(),
            options.getOnlyBeta() && !game.isBeta(),
            options.getNoSample() && game.isSample(),
            options.getOnlySample() && !game.isSample(),
            options.getNoPrototype() && game.isPrototype(),
            options.getOnlyPrototype() && !game.isPrototype(),
            options.getNoProgram() && game.isProgram(),
            options.getOnlyProgram() && !game.isProgram(),
            options.getNoAftermarket() && game.isAftermarket(),
            options.getOnlyAftermarket() && !game.isAftermarket(),
            options.getNoHomebrew() && game.isHomebrew(),
            options.getOnlyHomebrew() && !game.isHomebrew(),
            options.getNoUnverified() && !game.isVerified(),
            options.getOnlyUnverified() && game.isVerified(),
            options.getNoBad() && game.isBad(),
            options.getOnlyBad() && !game.isBad(),
        ]
        return !exclusions.contains(true)
    }

    private func noLanguageAllowed(_ game: Game) -> Bool {
        let langs = options.getFilterLanguage()
        guard !langs.isEmpty else { return false }
        return game.getLanguages().allSatisfy { !langs.contains($0) }
    }

    private func regionNotAllowed(_ game: Game) -> Bool {
        let regions = options.getFilterRegion()
        guard !regions.isEmpty else { return false }
        return game.getRegions().allSatisfy { !regions.contains($0) }
    }
}
