import Foundation

/// Apply any specified preference options to the games within each DAT.
public final class DatPreferer: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatPreferer.self))
    }

    /// Prefer some games (1G1R / single mode).
    public func prefer(_ dat: any DAT) -> any DAT {
        guard options.getSingle() else {
            prefixedLogger.trace(
                "\(dat.getName()): not running in single/1G1R mode, not preferring games"
            )
            return dat
        }

        guard !dat.getGames().isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no games to prefer")
            return dat
        }

        prefixedLogger.trace("\(dat.getName()): preferring DAT games")
        progressBar.setSymbol(ProgressBarSymbol.datPreferring)
        progressBar.resetProgress(dat.getParents().count)

        let preferredGames: [Game] = dat.getParents().compactMap { parent in
            progressBar.incrementCompleted(1)

            if parent.getGames().count < 2 {
                return parent.getGames().first
            }

            let ranked = parent.getGames().enumerated().sorted { one, two in
                sort((one.element, one.offset), (two.element, two.offset)) < 0
            }
            guard let preferred = ranked.first else { return nil }

            prefixedLogger.trace(
                "\(dat.getName()): \(parent.getName()) (parent): out of \(IntlUtil.toLocaleString(parent.getGames().count)) game\(parent.getGames().count == 1 ? "" : "s"), preferred: \(preferred.element.getName())"
            )
            return preferred.element.withProps(GameProps(cloneOf: nil))
        }
        let preferredDat = dat.withGames(preferredGames)

        let size = preferredDat
            .getGames()
            .flatMap { $0.getRoms() }
            .reduce(0) { $0 + $1.getSize() }
        prefixedLogger.trace(
            "\(preferredDat.getName()): preferred to \(IntlUtil.toLocaleString(preferredGames.count))/\(IntlUtil.toLocaleString(dat.getGames().count)) game\(preferredGames.count == 1 ? "" : "s") (\(FsUtil.sizeReadable(Int64(size))))"
        )

        prefixedLogger.trace("\(preferredDat.getName()): done preferring DAT games")
        return preferredDat
    }

    // MARK: - Sorting

    private func sort(_ one: (Game, Int), _ two: (Game, Int)) -> Int {
        preferGameRegexSort(one.0, two.0)
            .nonZero
            ?? preferRomRegexSort(one.0, two.0).nonZero
            ?? preferVerifiedSort(one.0, two.0).nonZero
            ?? preferGoodSort(one.0, two.0).nonZero
            ?? preferLanguagesSort(one.0, two.0).nonZero
            ?? preferRegionsSort(one.0, two.0).nonZero
            ?? preferRevisionSort(one.0, two.0).nonZero
            ?? preferRetailSort(one.0, two.0).nonZero
            ?? preferParentSort(one.0, two.0).nonZero
            // If there's truly no preference, then sort by the original index
            ?? (one.1 - two.1)
    }

    private func preferGameRegexSort(_ a: Game, _ b: Game) -> Int {
        guard let gameRegex = options.getPreferGameRegex(), !gameRegex.isEmpty else { return 0 }
        let aMatched = gameRegex.contains { Game.matches($0, in: a.getName()) } ? 0 : 1
        let bMatched = gameRegex.contains { Game.matches($0, in: b.getName()) } ? 0 : 1
        return aMatched - bMatched
    }

    private func preferRomRegexSort(_ a: Game, _ b: Game) -> Int {
        guard let romRegex = options.getPreferRomRegex(), !romRegex.isEmpty else { return 0 }
        let aMatched = romRegex.contains { regex in
            a.getRoms().contains { Game.matches(regex, in: $0.getName()) }
        } ? 0 : 1
        let bMatched = romRegex.contains { regex in
            b.getRoms().contains { Game.matches(regex, in: $0.getName()) }
        } ? 0 : 1
        return aMatched - bMatched
    }

    private func preferVerifiedSort(_ a: Game, _ b: Game) -> Int {
        guard options.getPreferVerified() else { return 0 }
        return (a.isVerified() ? 0 : 1) - (b.isVerified() ? 0 : 1)
    }

    private func preferGoodSort(_ a: Game, _ b: Game) -> Int {
        guard options.getPreferGood() else { return 0 }
        return (b.isBad() ? 0 : 1) - (a.isBad() ? 0 : 1)
    }

    private func preferLanguagesSort(_ a: Game, _ b: Game) -> Int {
        let preferLanguages = options.getPreferLanguages()
        guard !preferLanguages.isEmpty else { return 0 }

        let aLangs = Set(a.getLanguages())
        let bLangs = Set(b.getLanguages())
        for preferredLang in preferLanguages {
            if aLangs.contains(preferredLang) && bLangs.contains(preferredLang) {
                // Both games have this preferred language; tie so lower-priority languages don't tie-break
                return 0
            }
            if aLangs.contains(preferredLang) { return -1 }
            if bLangs.contains(preferredLang) { return 1 }
        }
        return 0
    }

    private func preferRegionsSort(_ a: Game, _ b: Game) -> Int {
        let preferRegions = options.getPreferRegions()
        guard !preferRegions.isEmpty else { return 0 }

        let aRegions = Set(a.getRegions())
        let bRegions = Set(b.getRegions())
        for preferredRegion in preferRegions {
            if aRegions.contains(preferredRegion) && bRegions.contains(preferredRegion) {
                // Both games have this preferred region; tie so lower-priority regions don't tie-break
                return 0
            }
            if aRegions.contains(preferredRegion) { return -1 }
            if bRegions.contains(preferredRegion) { return 1 }
        }
        return 0
    }

    private func preferRevisionSort(_ a: Game, _ b: Game) -> Int {
        if options.getPreferRevision() == .newer {
            return b.getRevision() - a.getRevision()
        }
        if options.getPreferRevision() == .older {
            return a.getRevision() - b.getRevision()
        }
        return 0
    }

    private func preferRetailSort(_ a: Game, _ b: Game) -> Int {
        guard options.getPreferRetail() else { return 0 }
        return (a.isRetail() ? 0 : 1) - (b.isRetail() ? 0 : 1)
    }

    private func preferParentSort(_ a: Game, _ b: Game) -> Int {
        guard options.getPreferParent() else { return 0 }
        return (a.isParent() ? 0 : 1) - (b.isParent() ? 0 : 1)
    }
}

private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
