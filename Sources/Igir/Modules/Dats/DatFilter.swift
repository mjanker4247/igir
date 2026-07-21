import Foundation

// Converted from src/modules/dats/datFilter.ts


    /// * Apply any specified filter options to the {@link Game}s in a {@link DAT}.
public class DatFilter extends Module {
  private let options: Options
  init(options: Options, progressBar: ProgressBar) {
    super.init(progressBar: progressBar, loggerPrefix: DatFilter.name)
    self.options = options
  }

      /// * Create a DAT after filtering.
  func filter(dat: DAT): DAT {
    // Return early if there aren't any games
    if (dat.getGames().count == 0) {
      self.prefixedLogger.trace("\(dat.getName()): no games to filter")
      return dat
    }

    self.prefixedLogger.trace("\(dat.getName()): filtering DAT")
    self.progressBar.setSymbol(ProgressBarSymbol.DAT_FILTERING)
    self.progressBar.resetProgress(dat.getGames().count)
    let filteredGames = dat.getParents().flatMap{ (parent in
      let games = parent.getGames().filter((game) => self.filterGame(game))
      if (games.count == parent.getGames().count) {
        // Nothing was filtered, return
        return games
      }

      // Elect a new parent in case it was filtered out
      if (games.some((game) => game.getName() == parent.getName())) {
        // Parent is still present, return
        return games
      }
      let newParent = games.first?.getName()
      return games.map((game) =>
        game.withProps({
          cloneOf: game.getName() == newParent ? nil : newParent,
        }),
      )
    })
    let filteredDat = dat.withGames(filteredGames)
    // TODO(cemmer): warning if every game was filtered out?

    if (filteredDat.getGames() == dat.getGames()) {
      self.prefixedLogger.trace("\(filteredDat.getName()): didn't filter out any games")
    } else {
      let size = filteredDat
        .getGames()
        .flatMap((game) => game.getRoms())
        .reduce((sum, rom) => sum + rom.getSize(), 0)
      self.prefixedLogger.trace(
        "\(filteredDat.getName()): filtered to \(IntlUtil.toLocaleString(filteredGames.count))/\(IntlUtil.toLocaleString(dat.getGames().count)) game\(filteredGames.count == 1 ? '' : 's') (\(FsUtil.sizeReadable(size)))",
      )
    }

    self.prefixedLogger.trace("\(filteredDat.getName()): done filtering DAT")
    return filteredDat
  }

      /// ******************
    ///    *
    ///    *     Filter     *
    ///    *
    ///    ******************

  private filterGame(game: Game): Bool {
    // If any condition evaluates to 'true', then the candidate will be excluded
    func return(
      [
        self.options.getFilterRegex() &&
          !self.options.getFilterRegex()?.some((regex) => regex.test(game.getName())),
        self.options.getFilterRegexExclude()?.some((regex) => regex.test(game.getName())),
        self.noLanguageAllowed(game),
        self.regionNotAllowed(game),
        self.options.getFilterCategoryRegex() &&
          !self.options
            .getFilterCategoryRegex()
            ?.some((regex) => game.getCategories().some((category) => regex.test(category))),
        self.options.getNoBios() && game.getIsBios(),
        self.options.getOnlyBios() && !game.getIsBios(),
        self.options.getNoDevice() && game.getIsDevice(),
        self.options.getOnlyDevice() && !game.getIsDevice(),
        self.options.getOnlyRetail() && !game.isRetail(),
        self.options.getNoUnlicensed() && game.isUnlicensed(),
        self.options.getOnlyUnlicensed() && !game.isUnlicensed(),
        self.options.getNoDebug() && game.isDebug(),
        self.options.getOnlyDebug() && !game.isDebug(),
        self.options.getNoDemo() && game.isDemo(),
        self.options.getOnlyDemo() && !game.isDemo(),
        self.options.getNoBeta() && game.isBeta(),
        self.options.getOnlyBeta() && !game.isBeta(),
        self.options.getNoSample() && game.isSample(),
        self.options.getOnlySample() && !game.isSample(),
        self.options.getNoPrototype() && game.isPrototype(),
        self.options.getOnlyPrototype() && !game.isPrototype(),
        self.options.getNoProgram() && game.isProgram(),
        self.options.getOnlyProgram() && !game.isProgram(),
        self.options.getNoAftermarket() && game.isAftermarket(),
        self.options.getOnlyAftermarket() && !game.isAftermarket(),
        self.options.getNoHomebrew() && game.isHomebrew(),
        self.options.getOnlyHomebrew() && !game.isHomebrew(),
        self.options.getNoUnverified() && !game.isVerified(),
        self.options.getOnlyUnverified() && game.isVerified(),
        self.options.getNoBad() && game.isBad(),
        self.options.getOnlyBad() && !game.isBad(),
      ].filter((val) => val == true).count == 0
    )
  }

  private noLanguageAllowed(game: Game): Bool {
    let langs = self.options.getFilterLanguage()
    if (langs.size == 0) {
      return false
    }
    return game.getLanguages().every((lang) => !langs.has(lang))
  }

  private regionNotAllowed(game: Game): Bool {
    let regions = self.options.getFilterRegion()
    if (regions.size == 0) {
      return false
    }
    return game.getRegions().every((region) => !regions.has(region))
  }
}