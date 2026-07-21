import Foundation

public struct RegionOption: Sendable {
    public let region: String
    public let long: String
    public let language: String
    public let regex: NSRegularExpression?

    public init(region: String, long: String, language: String, regex: String? = nil) {
        self.region = region
        self.long = long
        self.language = language
        self.regex = regex.flatMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
    }
}

public struct LanguageOption: Sendable {
    public let short: String
    public let long: String?

    public init(short: String, long: String? = nil) {
        self.short = short
        self.long = long
    }
}

/// Static regions and languages for parsing game names.
public enum Internationalization {
    public static let regionOptions: [RegionOption] = [
        RegionOption(region: "ARG", long: "Argentina", language: "ES", regex: #"\(AR\)"#),
        RegionOption(region: "AUS", long: "Australia", language: "EN", regex: #"\((A|AU)\)"#),
        RegionOption(region: "BEL", long: "Belgium", language: "FR", regex: #"\(BE\)"#),
        RegionOption(region: "BRA", long: "Brazil", language: "PT", regex: #"\((B|BR)\)"#),
        RegionOption(region: "CAN", long: "Canada", language: "EN", regex: #"\((C|CA)\)"#),
        RegionOption(region: "CHN", long: "China", language: "ZH", regex: #"\((C|CH|CHI|CN)\)"#),
        RegionOption(region: "DAN", long: "Denmark", language: "DA", regex: #"\(DK\)"#),
        RegionOption(region: "FRA", long: "France", language: "FR", regex: #"\((F|FR)\)"#),
        RegionOption(region: "FYN", long: "Finland", language: "FI", regex: #"\((FI|FN)\)"#),
        RegionOption(region: "GER", long: "Germany", language: "DE", regex: #"\((DE|G|GE)\)"#),
        RegionOption(region: "GRE", long: "Greece", language: "EL", regex: #"\(GR\)"#),
        RegionOption(region: "HK", long: "Hong Kong", language: "ZH", regex: #"\(HK\)"#),
        RegionOption(region: "HOL", long: "Netherlands", language: "NL", regex: #"\((D|H|NL)\)"#),
        RegionOption(region: "ITA", long: "Italy", language: "IT", regex: #"\((I|IT)\)"#),
        RegionOption(region: "JPN", long: "Japan", language: "JA", regex: #"\((1|J|JP)\)"#),
        RegionOption(region: "KOR", long: "Korea", language: "KO", regex: #"\((K|KR)\)"#),
        RegionOption(region: "MEX", long: "Mexico", language: "ES", regex: #"\(MX\)"#),
        RegionOption(region: "NOR", long: "Norway", language: "NO", regex: #"\(No\)"#),
        RegionOption(region: "NZ", long: "New Zealand", language: "EN"),
        RegionOption(region: "POR", long: "Portugal", language: "PT", regex: #"\((P|PT)\)"#),
        RegionOption(region: "RUS", long: "Russia", language: "RU", regex: #"\((R|RU)\)"#),
        RegionOption(region: "SPA", long: "Spain", language: "ES", regex: #"\((ES|S)\)"#),
        RegionOption(region: "SWE", long: "Sweden", language: "SV", regex: #"\((SE|SW)\)"#),
        RegionOption(region: "TAI", long: "Taiwan", language: "ZH", regex: #"\(TW\)"#),
        RegionOption(region: "UK", long: "United Kingdom", language: "EN", regex: #"\((GB|UK)\)"#),
        RegionOption(region: "UNK", long: "Unknown", language: "EN", regex: #"\(Unk\)"#),
        RegionOption(region: "USA", long: "USA", language: "EN", regex: #"\((4|5|U|US)\)"#),
        RegionOption(region: "ASI", long: "Asia", language: "ZH", regex: #"\(As\)"#),
        RegionOption(region: "EUR", long: "Europe", language: "EN", regex: #"\((8|E|EU|PAL)\)"#),
        RegionOption(region: "", long: "Scandinavia", language: ""),
        RegionOption(region: "WORLD", long: "World", language: "EN", regex: #"\((F|W|WO)\)"#),
    ]

    public static let languageOptions: [LanguageOption] = [
        LanguageOption(short: "DA", long: "DAN"),
        LanguageOption(short: "DE", long: "GER"),
        LanguageOption(short: "EL"),
        LanguageOption(short: "EN", long: "ENG"),
        LanguageOption(short: "ES", long: "SPA"),
        LanguageOption(short: "FI"),
        LanguageOption(short: "FR", long: "FRE"),
        LanguageOption(short: "IT", long: "ITA"),
        LanguageOption(short: "JA"),
        LanguageOption(short: "KO"),
        LanguageOption(short: "NL", long: "DUT"),
        LanguageOption(short: "NO", long: "NOR"),
        LanguageOption(short: "PT"),
        LanguageOption(short: "RU"),
        LanguageOption(short: "SV", long: "SWE"),
        LanguageOption(short: "ZH", long: "CHI"),
    ]

    public static let regionCodes: [String] = {
        Array(Set(regionOptions.map { $0.region.uppercased() }.filter { !$0.isEmpty })).sorted()
    }()

    public static let regionNames: [String] = {
        Array(Set(regionOptions.map { $0.long }.filter { !$0.isEmpty })).sorted()
    }()

    public static let languages: [String] = {
        Array(Set(regionOptions.map { $0.language.uppercased() }.filter { !$0.isEmpty })).sorted()
    }()
}
