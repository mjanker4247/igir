import Foundation

/// Infer parents for all DATs, even those that already have some parents.
public final class DatParentInferrer: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatParentInferrer.self))
    }

    public func infer(_ dat: any DAT) -> any DAT {
        if dat.hasParentCloneInfo() && !options.getDatIgnoreParentClone() {
            prefixedLogger.trace("\(dat.getName()): DAT has parent/clone info, skipping")
            return dat
        }

        guard !dat.getGames().isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no games to process")
            return dat
        }

        prefixedLogger.trace(
            "\(dat.getName()): inferring parents for \(IntlUtil.toLocaleString(dat.getGames().count)) game\(dat.getGames().count == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.datGroupingSimilar)
        progressBar.resetProgress(dat.getGames().count)

        var strippedNamesToGames: [String: [Game]] = [:]
        for game in dat.getGames() {
            var strippedGameName = game.getName()
            strippedGameName = Self.stripGameRegionAndLanguage(strippedGameName)
            strippedGameName = Self.stripGameVariants(strippedGameName)
            strippedNamesToGames[strippedGameName, default: []].append(game)
        }

        let groupedGames = strippedNamesToGames
            .sorted { $0.key.localizedCompare($1.key) == .orderedAscending }
            .map(\.value)

        let newGames = groupedGames.flatMap { Self.electParent($0) }
        let inferredDat = dat.withGames(newGames)
        prefixedLogger.trace(
            "\(inferredDat.getName()): grouped to \(IntlUtil.toLocaleString(inferredDat.getParents().count)) parent\(inferredDat.getParents().count == 1 ? "" : "s")"
        )
        prefixedLogger.trace("done inferring parents")
        return inferredDat
    }

    private static func stripGameRegionAndLanguage(_ name: String) -> String {
        var strippedName = name
        strippedName = replace(regionCodesRegex, in: strippedName)
        strippedName = replace(regionNamesRegex, in: strippedName)
        strippedName = replace(latinAmericaRegex, in: strippedName)
        for option in Internationalization.regionOptions {
            if let regex = option.regex {
                strippedName = replace(regex, in: strippedName)
            }
        }
        strippedName = replace(languagesRegex, in: strippedName)
        strippedName = replace(multiSpaceRegex, in: strippedName).trimmingCharacters(in: .whitespacesAndNewlines)
        return strippedName
    }

    private static func stripGameVariants(_ name: String) -> String {
        var output = name
        for regex in variantRegexes {
            output = replace(regex, in: output)
        }
        output = replace(tosecInlineVersionRegex, in: output, template: "$1 $2")
        output = replace(yearAbbreviationRegex, in: output, template: "$1")
        output = replace(multiSpaceRegex, in: output).trimmingCharacters(in: .whitespacesAndNewlines)
        return output
    }

    private static func electParent(_ games: [Game]) -> [Game] {
        var strippedNamesToGames: [String: Game] = [:]
        for game in games {
            var strippedGameName = game.getName()
            strippedGameName = stripGameRegionAndLanguage(strippedGameName)
            if strippedNamesToGames[strippedGameName] == nil {
                strippedNamesToGames[strippedGameName] = game
            }
        }

        return games.enumerated().map { idx, game in
            var strippedGameName = game.getName()
            strippedGameName = stripGameRegionAndLanguage(strippedGameName)
            strippedGameName = stripGameVariants(strippedGameName)

            if let retailParent = strippedNamesToGames[strippedGameName] {
                if retailParent.hashCode() == game.hashCode() {
                    return game.withProps(GameProps(cloneOf: nil, cloneOfId: nil))
                }
                if retailParent.getId() != nil {
                    return game.withProps(GameProps(cloneOfId: retailParent.getId(), cloneOf: nil))
                }
                return game.withProps(GameProps(cloneOfId: nil, cloneOf: retailParent.getName()))
            }

            if idx == 0 {
                return game.withProps(GameProps(cloneOf: nil, cloneOfId: nil))
            }
            if games[0].getId() != nil {
                return game.withProps(GameProps(cloneOfId: games[0].getId(), cloneOf: nil))
            }
            return game.withProps(GameProps(cloneOfId: nil, cloneOf: games[0].getName()))
        }
    }

    private static func replace(_ regex: NSRegularExpression, in string: String, template: String = "") -> String {
        regex.stringByReplacingMatches(in: string, range: NSRange(string.startIndex..., in: string), withTemplate: template)
    }

    private static let regionCodesRegex: NSRegularExpression = {
        let codes = Internationalization.regionCodes.joined(separator: "|")
        return try! NSRegularExpression(pattern: "\\(((\(codes))[,+-]? ?)+)\\)", options: [.caseInsensitive])
    }()

    private static let regionNamesRegex: NSRegularExpression = {
        let names = Internationalization.regionNames.joined(separator: "|")
        return try! NSRegularExpression(pattern: "\\(((\(names))[,+-]? ?)+)\\)", options: [.caseInsensitive])
    }()

    private static let latinAmericaRegex = try! NSRegularExpression(pattern: #"\(Latin America\)"#, options: [.caseInsensitive])

    private static let languagesRegex: NSRegularExpression = {
        let languages = Internationalization.languages.joined(separator: "|")
        return try! NSRegularExpression(pattern: "\\(((\(languages))[,+-]? ?)+)\\)", options: [.caseInsensitive])
    }()
    private static let multiSpaceRegex = try! NSRegularExpression(pattern: #"  +"#)

    private static let variantRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\(Alt( [a-z0-9. ]*)?\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Collector's Edition\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Digital Release\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Disney Classic Games\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Evercade\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Extra Box\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #" - European Version"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Fukkokuban\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Genteiban\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Limited[^)]+Edition\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Limited Run Games\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(LodgeNet\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Made in [^)]+\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Major Wave\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\((Midway Classics)\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Premium [^)]+\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Preview Disc\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(QUByte Classics\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Recalled\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Renkaban\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Reprint\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Rerelease\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Retro-Bit\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\((Rev|Version)\s*[a-z0-9.-]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Seisanban\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Shotenban\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Special Pack\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Steam\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Switch Online\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]+ the Best\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Taiouban[^)]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Tokubetsu-?ban[^)]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([^)]*Virtual Console\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\([0-9]{4}-[0-9]{2}-[0-9]{2}\)"#),
        Game.aftermarketRegex, Game.alphaRegex, Game.betaRegex,
        try! NSRegularExpression(pattern: #"\(Build [a-z0-9. ]+\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Bung\)"#, options: [.caseInsensitive]),
        Game.debugRegex, Game.demoRegex, Game.hackParenRegex, Game.homebrewRegex,
        try! NSRegularExpression(pattern: #"\(Kiosk[^)]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Not for Resale\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(PD\)"#, options: [.caseInsensitive]),
        Game.piratedParenRegex, Game.programRegex, Game.prototypeRegex, Game.sampleRegex,
        try! NSRegularExpression(pattern: #"\(Spaceworld[a-z0-9. ]*\)"#, options: [.caseInsensitive]),
        Game.unlicensedRegex,
        try! NSRegularExpression(pattern: #"\(v[0-9.-]+[a-z]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(Version [0-9.]+[a-z]*\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\[!\]"#),
        try! NSRegularExpression(pattern: #"\[a[0-9]*\]"#),
        Game.badRegex,
        try! NSRegularExpression(pattern: #"\[bf\]"#),
        try! NSRegularExpression(pattern: #"\[c\]"#),
        Game.fixedRegex, Game.hackBracketRegex,
        try! NSRegularExpression(pattern: #"\[MIA\]"#),
        Game.overdumpRegex,
        try! NSRegularExpression(pattern: #"\[!p\]"#),
        Game.piratedBracketRegex, Game.trainerRegex, Game.translatedRegex,
        try! NSRegularExpression(pattern: #"\[x\]"#),
        try! NSRegularExpression(pattern: #"\(Wxn\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\((SC-3000|SG-1000|SF-7000|GG2SMS|MSX2SMS|SG2GG)\)"#),
        try! NSRegularExpression(pattern: #"\[(v|eb|eba|ebb|f125|f126)\]"#),
        try! NSRegularExpression(pattern: #"\((IQue|MB|MB2GBA)\)"#),
        try! NSRegularExpression(pattern: #"\[(C|S|BF)\]"#),
        try! NSRegularExpression(pattern: #"\((1|4|5|8|F|B|J-Cart|SN|REVXB|REVSC02|MP|MD Bundle|Alt Music)\)"#),
        try! NSRegularExpression(pattern: #"\[(c|x)\]"#),
        try! NSRegularExpression(pattern: #"\((RU|PC10|VS|Aladdin|Sachen|KC|FamiStudio|PRG0|PRG1|FDS Hack|GBA E-reader|E-GC|J-GC)\)"#),
        try! NSRegularExpression(pattern: #"\[(FDS|FCN|U)\]"#),
        try! NSRegularExpression(pattern: #"\((BS|ST|NP|NSS)\)"#),
        try! NSRegularExpression(pattern: #"\((Beta-WIP|Debug Version|GC|Save|Save-PAL|Z64-Save)\)"#),
        try! NSRegularExpression(pattern: #"\((AE|AL|AS|AT|AU|BA|BE|BG|BR|CA|CH|CL|CN|CS|CY|CZ|DE|DK|EE|EG|ES|EU|FI|FR|GB|GR|HK|HR|HU|ID|IE|IL|IN|IR|IS|IT|JO|JP|KR|LT|LU|LV|MN|MX|MY|NL|NO|NP|NZ|OM|PE|PH|PL|PT|QA|RO|RU|SE|SG|SI|SK|TH|TR|TW|US|VN|YU|ZA)\)"#),
        try! NSRegularExpression(pattern: #"\((ar|bg|bs|cs|cy|da|de|el|en|eo|es|et|fa|fi|fr|ga|gu|he|hi|hr|hu|is|it|ja|ko|lt|lv|ms|nl|no|pl|pt|ro|ru|sk|sl|sq|sr|sv|th|tr|ur|vi|yi|zh)\)"#),
        try! NSRegularExpression(pattern: #"\((demo|demo-kiosk|demo-playable|demo-rolling|demo-slideshow)\)"#),
        try! NSRegularExpression(pattern: #"\([0-9x]{4}(-[0-9x]{2}(-[0-9x]{2})?)?\)"#),
        try! NSRegularExpression(pattern: #"\((CGA|EGA|HGC|MCGA|MDA|NTSC|NTSC-PAL|PAL|PAL-60|PAL-NTSC|SVGA|VGA|XGA)\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(M[0-9]+\)"#),
        try! NSRegularExpression(pattern: #"\((CW|CW-R|FW|GW|GW-R|LW|PD|SW|SW-R)\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\((alpha|beta|preview|pre-release|proto)\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(\[(cr|f|h|m|p|t|tr|o|u|v|b|a|!)([0-9]+| [^\]]+)?\])+"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(SGB Enhanced\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(GB Compatible\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(GameCube\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(NP\)"#),
        try! NSRegularExpression(pattern: #"\[[0-9A-Z ]+(, )?+\]$"#),
        try! NSRegularExpression(pattern: #"\[[0-9]+S\]"#),
        try! NSRegularExpression(pattern: #"\[(compilation|data identical to retail|fixed version|keyboard|limited edition|req\. microphone|scrambled|unscrambled|white label)\]"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"for Dreamcast"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(MP\)"#),
        try! NSRegularExpression(pattern: #"\(RE?-?[0-9]*\)"#),
        try! NSRegularExpression(pattern: #"\(EDC\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\(PSone Books\)"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"[(\]](SCES|SCUS|SLES|SLUS)-[0-9]+[(\]]"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\((Arcade|AVTool|Debug|Disc|Patch|Shop|Tool)\)"#),
        try! NSRegularExpression(pattern: #"[(\]][UN][CLP][AEJKU][BFGHJMSXZ]-[0-9]+[(\]]"#, options: [.caseInsensitive]),
    ]

    private static let tosecInlineVersionRegex = try! NSRegularExpression(pattern: #"(\W)v[0-9]+\.[0-9]+(\W)"#, options: [.caseInsensitive])
    private static let yearAbbreviationRegex = try! NSRegularExpression(pattern: #"'([0-9][0-9])"#)
}
