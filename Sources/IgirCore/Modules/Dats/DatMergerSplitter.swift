import Foundation

/// Process a DAT with the ROM merge mode specified.
public final class DatMergerSplitter: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatMergerSplitter.self))
    }

    public func merge(_ dat: any DAT) -> any DAT {
        guard let mergeMode = options.getMergeRoms() else {
            prefixedLogger.trace("\(dat.getName()): no ROM merge option provided, doing nothing")
            return dat
        }

        guard dat.hasParentCloneInfo() else {
            prefixedLogger.trace("\(dat.getName()): DAT doesn't have parent/clone info, doing nothing")
            return dat
        }

        let gameNamesToGames = Dictionary(uniqueKeysWithValues: dat.getGames().map { ($0.getName(), $0) })

        prefixedLogger.trace(
            "\(dat.getName()): merging & splitting \(IntlUtil.toLocaleString(dat.getGames().count)) game\(dat.getGames().count == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.datMergeSplit)
        progressBar.resetProgress(dat.getGames().count)

        let newGames = dat.getParents().flatMap { parent in
            mergeParent(dat: dat, parent: parent, gameNamesToGames: gameNamesToGames, mergeMode: mergeMode)
        }
        let newDat = dat.withGames(newGames)
        prefixedLogger.trace(
            "\(newDat.getName()): merged/split to \(IntlUtil.toLocaleString(newDat.getGames().count)) game\(newDat.getGames().count == 1 ? "" : "s")"
        )
        prefixedLogger.trace("\(newDat.getName()): done merging & splitting")
        return newDat
    }

    private func mergeParent(
        dat: any DAT,
        parent: Parent,
        gameNamesToGames: [String: Game],
        mergeMode: MergeMode
    ) -> [Game] {
        var games = parent.getGames().map { game in
            game.withProps(GameProps(
                roms: game.getRoms()
                    .filter { $0.getStatus() != .nodump }
                    .uniqued(by: { $0.getName() }),
                disks: game.getDisks().filter { $0.getStatus() != .nodump }
            ))
        }

        if mergeMode == .fullNonMerged {
            games = games.map { game in
                let deviceRoms = game.getDeviceRefs()
                    .map { $0.getName() }
                    .uniqued()
                    .compactMap { gameNamesToGames[$0] }
                    .flatMap { $0.getRoms().filter { $0.getStatus() != .nodump } }
                return game.withProps(GameProps(roms: deviceRoms + game.getRoms()))
            }
        }

        if mergeMode != .fullNonMerged {
            games = games.map { game in
                guard let romOfName = game.getRomOf() else { return game }

                var biosGame: Game?
                var romOf: String? = romOfName
                while let currentRomOf = romOf {
                    guard let romOfGame = gameNamesToGames[currentRomOf] else {
                        prefixedLogger.trace("\(dat.getName()): invalid romOf: \(currentRomOf)")
                        return game
                    }
                    biosGame = romOfGame
                    romOf = biosGame?.getRomOf()
                }

                guard var resolvedBiosGame = biosGame else { return game }

                if !resolvedBiosGame.getIsBios() {
                    resolvedBiosGame = resolvedBiosGame.withProps(GameProps(
                        roms: resolvedBiosGame.getRoms().filter { $0.getBios() != nil }
                    ))
                }

                return game.withProps(GameProps(
                    roms: Self.diffGameRoms(resolvedBiosGame.getRoms(), game.getRoms())
                ))
            }
        }

        if mergeMode == .split || mergeMode == .merged {
            games = games.map { game in
                guard let cloneOf = game.getCloneOf() else { return game }
                guard let parentGame = gameNamesToGames[cloneOf] else {
                    prefixedLogger.trace(
                        "\(dat.getName()): \(game.getName()) references an invalid parent: \(cloneOf)"
                    )
                    return game
                }
                return game.withProps(GameProps(
                    roms: Self.diffGameRoms(parentGame.getRoms(), game.getRoms()),
                    disks: Self.diffGameRoms(parentGame.getDisks(), game.getDisks())
                ))
            }
        }

        let parentGames = games.filter { $0.isParent() }
        let cloneGames = games.filter { $0.isClone() }

        if mergeMode != .merged {
            if !parentGames.isEmpty {
                return parentGames + cloneGames
            }
            return cloneGames
        }

        let cloneRoms = cloneGames.flatMap { game in
            game.getRoms().map { rom in
                ROM(ROMProps(
                    name: "\(game.getName())\\\(rom.getName())",
                    size: rom.getSize(),
                    crc32: rom.getCrc32(),
                    md5: rom.getMd5(),
                    sha1: rom.getSha1(),
                    sha256: rom.getSha256(),
                    status: rom.getStatus(),
                    merge: rom.getMerge(),
                    bios: rom.getBios()
                ))
            }
        }
        let allRomsDeduplicated = (cloneRoms + parentGames.flatMap { $0.getRoms() }).uniqued(by: { $0.hashCode() })
        let cloneDisks = cloneGames.flatMap { $0.getDisks() }
        let allDisksDeduplicated = (cloneDisks + parentGames.flatMap { $0.getDisks() }).uniqued(by: { $0.getName() })

        guard let firstParent = parentGames.first else { return [] }
        return [firstParent.withProps(GameProps(roms: allRomsDeduplicated, disks: allDisksDeduplicated))]
    }

    private static func diffGameRoms<T: ROM>(_ parentRoms: [T], _ childRoms: [T]) -> [T] {
        var parentRomNamesToHashCodes: [String: String] = [:]
        for rom in parentRoms {
            parentRomNamesToHashCodes[rom.getName()] = rom.hashCode()
        }

        return childRoms.filter { rom in
            let parentName = rom.getMerge() ?? rom.getName()
            guard let parentHashCode = parentRomNamesToHashCodes[parentName] else { return true }
            return parentHashCode != rom.hashCode()
        }
    }
}

private extension Array {
    func uniqued<T: Hashable>(by key: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(key($0)).inserted }
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
