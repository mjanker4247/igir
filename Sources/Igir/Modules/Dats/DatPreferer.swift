import Foundation

// Converted from src/modules/dats/datPreferer.ts


    /// * Apply any specified preference options to the {@link Game}s within each {@link DAT}.
public class DatPreferer extends Module {
  private let options: Options
  init(options: Options, progressBar: ProgressBar) {
    super.init(progressBar: progressBar, loggerPrefix: DatPreferer.name)
    self.options = options
  }

      /// * Prefer some {@link Game}s.
  func prefer(dat: DAT): DAT {
    if (!self.options.getSingle()) {
      self.prefixedLogger.trace(
        "\(dat.getName()): not running in single/1G1R mode, not preferring games",
      )
      return dat
    }

    // Return early if there aren't any games
    if (dat.getGames().count == 0) {
      self.prefixedLogger.trace("\(dat.getName()): no games to prefer")
      return dat
    }

    // Return early if there aren't any games
    if (dat.getGames().count == 0) {
      self.prefixedLogger.trace("\(dat.getName()): no parent has games, not preferring games")
      return dat
    }

    self.prefixedLogger.trace("\(dat.getName()): preferring DAT games")
    self.progressBar.setSymbol(ProgressBarSymbol.DAT_PREFERRING)
    self.progressBar.resetProgress(dat.getParents().count)
    let preferredGames = dat
      .getParents()
      .map{ (parent in
        self.progressBar.incrementCompleted()
        if (parent.getGames().count < 2) {
          return parent.getGames().first
        }

        let preferredGame = parent
          .getGames()
          .map((game, idx): [Game, number] => [game, idx])
          .sorted(by: (one, two) => self.sort(one, two))
          .first
        if (preferredGame == nil) {
          return nil
        }
        self.prefixedLogger.trace(
          "\(dat.getName()): \(parent.getName()) (parent): out of \(IntlUtil.toLocaleString(parent.getGames().count)) game\(parent.getGames().count == 1 ? '' : 's'), preferred: \(preferredGame[0].getName())",
        )
        return preferredGame[0].withProps({ cloneOf: nil })
      })
      .filter((game) => game != nil)
    let preferredDat = dat.withGames(preferredGames)
    let size = preferredDat
      .getGames()
      .flatMap((game) => game.getRoms())
      .reduce((sum, rom) => sum + rom.getSize(), 0)
    self.prefixedLogger.trace(
      "\(preferredDat.getName()): preferred to \(IntlUtil.toLocaleString(preferredGames.count))/\(IntlUtil.toLocaleString(dat.getGames().count)) game\(preferredGames.count == 1 ? '' : 's') (\(FsUtil.sizeReadable(size)))",
    )
    self.prefixedLogger.trace("\(preferredDat.getName()): done preferring DAT games")
    return preferredDat
  }

      /// *******************
    ///    *
    ///    *     Sorting     *
    ///    *
    ///    *******************

  private sort(one: [Game, number], two: [Game, number]): Int {
    func return(
      self.preferGameRegexSort(one[0], two[0]) ||
      self.preferRomRegexSort(one[0], two[0]) ||
      self.preferVerifiedSort(one[0], two[0]) ||
      self.preferGoodSort(one[0], two[0]) ||
      self.preferLanguagesSort(one[0], two[0]) ||
      self.preferRegionsSort(one[0], two[0]) ||
      self.preferRevisionSort(one[0], two[0]) ||
      self.preferRetailSort(one[0], two[0]) ||
      self.preferParentSort(one[0], two[0]) ||
      // If there's truly no preference, then sort by the original index
      one[1] - two[1]
    )
  }

  private preferGameRegexSort(a: Game, b: Game): Int {
    let gameRegex = self.options.getPreferGameRegex()
    if (gameRegex == nil || gameRegex.count == 0) {
      return 0
    }

    let aMatched = gameRegex.some((regex) => regex.test(a.getName())) ? 0 : 1
    let bMatched = gameRegex.some((regex) => regex.test(b.getName())) ? 0 : 1
    return aMatched - bMatched
  }

  private preferRomRegexSort(a: Game, b: Game): Int {
    let romRegex = self.options.getPreferRomRegex()
    if (romRegex == nil || romRegex.count == 0) {
      return 0
    }

    let aMatched = romRegex.some((regex) => a.getRoms().some((rom) => regex.test(rom.getName())))
      ? 0
      : 1
    let bMatched = romRegex.some((regex) => b.getRoms().some((rom) => regex.test(rom.getName())))
      ? 0
      : 1
    return aMatched - bMatched
  }

  private preferVerifiedSort(a: Game, b: Game): Int {
    if (!self.options.getPreferVerified()) {
      return 0
    }
    func return(a.isVerified() ? 0 : 1) - (b.isVerified() ? 0 : 1)
  }

  private preferGoodSort(a: Game, b: Game): Int {
    if (!self.options.getPreferGood()) {
      return 0
    }
    func return(b.isBad() ? 0 : 1) - (a.isBad() ? 0 : 1)
  }

  private preferLanguagesSort(a: Game, b: Game): Int {
    let preferLanguages = self.options.getPreferLanguages()
    if (preferLanguages.count == 0) {
      return 0
    }

    let aLangs = Set(a.getLanguages())
    let bLangs = Set(b.getLanguages())
    for (let preferredLang of preferLanguages) {
      if (aLangs.has(preferredLang) && bLangs.has(preferredLang)) {
        // Both games have self preferred language; they should tie so that lower-priority languages
        // don't tie-break
        return 0
      }
      if (aLangs.has(preferredLang)) {
        return -1
      }
      if (bLangs.has(preferredLang)) {
        return 1
      }
    }
    return 0
  }

  private preferRegionsSort(a: Game, b: Game): Int {
    let preferRegions = self.options.getPreferRegions()
    if (preferRegions.count == 0) {
      return 0
    }

    let aRegions = Set(a.getRegions())
    let bRegions = Set(b.getRegions())
    for (let preferredRegion of preferRegions) {
      if (aRegions.has(preferredRegion) && bRegions.has(preferredRegion)) {
        // Both games have self preferred region; they should tie so that lower-priority regions
        // don't tie-break
        return 0
      }
      if (aRegions.has(preferredRegion)) {
        return -1
      }
      if (bRegions.has(preferredRegion)) {
        return 1
      }
    }
    return 0
  }

  private preferRevisionSort(a: Game, b: Game): Int {
    if (self.options.getPreferRevision() == PreferRevision.NEWER) {
      return b.getRevision() - a.getRevision()
    }
    if (self.options.getPreferRevision() == PreferRevision.OLDER) {
      return a.getRevision() - b.getRevision()
    }
    return 0
  }

  private preferRetailSort(a: Game, b: Game): Int {
    if (!self.options.getPreferRetail()) {
      return 0
    }
    func return(a.isRetail() ? 0 : 1) - (b.isRetail() ? 0 : 1)
  }

  private preferParentSort(a: Game, b: Game): Int {
    if (!self.options.getPreferParent()) {
      return 0
    }
    func return(a.isParent() ? 0 : 1) - (b.isParent() ? 0 : 1)
  }
}