import Foundation

public enum GameType: String, Sendable {
    case aftermarket = "Aftermarket"
    case alpha = "Alpha"
    case bad = "Bad"
    case beta = "Beta"
    case bios = "BIOS"
    case cracked = "Cracked"
    case debug = "Debug"
    case demo = "Demo"
    case device = "Device"
    case fixed = "Fixed"
    case hacked = "Hacked"
    case homebrew = "Homebrew"
    case overdump = "Overdump"
    case pendingDump = "Pending Dump"
    case pirated = "Pirated"
    case program = "Program"
    case prototype = "Prototype"
    case retail = "Retail"
    case sample = "Sample"
    case trained = "Trained"
    case translated = "Translated"
    case unlicensed = "Unlicensed"
}

public struct GameProps: Sendable {
    public var name: String?
    public var isBios: String?
    public var cloneOf: String?
    public var romOf: String?
    public var release: [Release]?
    public var roms: [ROM]?
    public var disks: [Disk]?
    public var categories: [String]?
    public var description: String?
    public var id: String?
    public var cloneOfId: String?
    public var isDevice: String?
    public var manufacturer: String?
    public var deviceRef: [DeviceRef]?
    public var genre: String?
    public var dir2datSource: String?
    public var region: String?
    public var language: String?

    public init(
        name: String? = nil,
        isBios: String? = nil,
        cloneOf: String? = nil,
        romOf: String? = nil,
        release: [Release]? = nil,
        roms: [ROM]? = nil,
        disks: [Disk]? = nil,
        categories: [String]? = nil,
        description: String? = nil,
        id: String? = nil,
        cloneOfId: String? = nil,
        isDevice: String? = nil,
        manufacturer: String? = nil,
        deviceRef: [DeviceRef]? = nil,
        genre: String? = nil,
        dir2datSource: String? = nil,
        region: String? = nil,
        language: String? = nil
    ) {
        self.name = name
        self.isBios = isBios
        self.cloneOf = cloneOf
        self.romOf = romOf
        self.release = release
        self.roms = roms
        self.disks = disks
        self.categories = categories
        self.description = description
        self.id = id
        self.cloneOfId = cloneOfId
        self.isDevice = isDevice
        self.manufacturer = manufacturer
        self.deviceRef = deviceRef
        self.genre = genre
        self.dir2datSource = dir2datSource
        self.region = region
        self.language = language
    }
}

/// A logical game containing ROMs and region releases.
open class Game: Codable, @unchecked Sendable {
    // MARK: - Regex constants

    public static let biosRegex = try! NSRegularExpression(pattern: #"\[BIOS\]"#, options: [.caseInsensitive])
    public static let revisionNumberRegex = try! NSRegularExpression(pattern: #"\((Rev|Version)\s*([0-9.]+)\)"#, options: [.caseInsensitive])
    public static let revisionLetterRegex = try! NSRegularExpression(pattern: #"\(Rev\s*([A-Z])\)"#, options: [.caseInsensitive])
    public static let tosecVersionRegex = try! NSRegularExpression(pattern: #"\Wv([0-9]+\.[0-9]+)\W"#, options: [.caseInsensitive])
    public static let ringCodeRegex = try! NSRegularExpression(pattern: #"\(RE?-?([0-9]*)\)"#, options: [.caseInsensitive])
    public static let aftermarketRegex = try! NSRegularExpression(pattern: #"\(Aftermarket[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let alphaRegex = try! NSRegularExpression(pattern: #"\(Alpha[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let alternateRegex = try! NSRegularExpression(pattern: #"\(Alt( [a-z0-9. ]*)?\)|\[a[0-9]*\]"#, options: [.caseInsensitive])
    public static let badRegex = try! NSRegularExpression(pattern: #"\[b[0-9]*\]"#)
    public static let betaRegex = try! NSRegularExpression(pattern: #"\(Beta[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let crackedRegex = try! NSRegularExpression(pattern: #"\[cr([0-9]+| [^\]]+)?\]"#)
    public static let debugRegex = try! NSRegularExpression(pattern: #"\(Debug[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let demoRegex = try! NSRegularExpression(
        pattern: #"(?i)\(Demo[a-z0-9. -]*\)|@barai|\(Kiosk[a-z0-9. -]*\)|\(Preview\)|GameCube Preview|Kiosk Demo Disc|PS2 Kiosk|PSP System Kiosk|Taikenban|Trial Edition"#
    )
    public static let enhancementChipRegex = try! NSRegularExpression(pattern: #"\(Enhancement Chip\)"#, options: [.caseInsensitive])
    public static let fixedRegex = try! NSRegularExpression(pattern: #"\[f[0-9]*\]"#)
    public static let homebrewRegex = try! NSRegularExpression(pattern: #"\(Homebrew[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let miaRegex = try! NSRegularExpression(pattern: #"\[MIA\]"#, options: [.caseInsensitive])
    public static let overdumpRegex = try! NSRegularExpression(pattern: #"\[o[0-9]*\]"#)
    public static let piratedParenRegex = try! NSRegularExpression(pattern: #"\(Pirate[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let piratedBracketRegex = try! NSRegularExpression(pattern: #"\[p[0-9]*\]"#)
    public static let programRegex = try! NSRegularExpression(pattern: #"\([a-z0-9. ]*Program\)|(Check|Sample) Program"#, options: [.caseInsensitive])
    public static let prototypeRegex = try! NSRegularExpression(pattern: #"\([^)]*Proto[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let sampleRegex = try! NSRegularExpression(pattern: #"\([^)]*Sample[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let translatedRegex = try! NSRegularExpression(pattern: #"\[T[+-][^\]]+\]"#)
    public static let unlicensedRegex = try! NSRegularExpression(pattern: #"\(Unl[a-z0-9. ]*\)"#, options: [.caseInsensitive])
    public static let bungFixRegex = try! NSRegularExpression(pattern: #"\(Bung\)|\[bf\]"#, options: [.caseInsensitive])
    public static let hackParenRegex = try! NSRegularExpression(pattern: #"\(Hack\)"#, options: [.caseInsensitive])
    public static let hackBracketRegex = try! NSRegularExpression(pattern: #"\[h[a-zA-Z90-9+]*\]"#)
    public static let trainerRegex = try! NSRegularExpression(pattern: #"\[t[0-9]*\]"#)
    public static let twoLetterLanguageRegex = try! NSRegularExpression(pattern: #"\(([a-zA-Z]{2}([,+-][a-zA-Z]{2})*)\)"#)
    public static let threeLetterLanguageRegex = try! NSRegularExpression(pattern: #"\(([a-zA-Z]{3}(-[a-zA-Z]{3})*)\)"#)

    public static let longRegionsRegex: NSRegularExpression = {
        let longs = Internationalization.regionOptions.map(\.long).joined(separator: "|")
        let pattern = "\\(((\(longs))(, (\(longs)))*\\)"
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    public let name: String
    public let isBios: String
    public let cloneOf: String?
    public let romOf: String?
    public let release: [Release]
    public let roms: [ROM]
    public let disks: [Disk]
    public let categories: [String]
    public let description: String?
    public let id: String?
    public let cloneOfId: String?
    public let isDevice: String
    public let manufacturer: String?
    public let deviceRef: [DeviceRef]
    public let genre: String?
    public let dir2datSource: String?
    public let region: String?
    public let language: String?

    enum CodingKeys: String, CodingKey {
        case name, description, id, manufacturer, genre, release, region, language
        case isBios = "isbios"
        case cloneOf = "cloneof"
        case romOf = "romof"
        case roms = "rom"
        case disks = "disk"
        case categories = "category"
        case cloneOfId = "cloneofid"
        case isDevice = "isdevice"
        case deviceRef = "device_ref"
        case dir2datSource
    }

    public init(_ props: GameProps = GameProps()) {
        self.name = props.name ?? ""
        self.isBios = props.isBios ?? "no"
        self.cloneOf = props.cloneOf
        self.romOf = props.romOf
        self.release = props.release ?? []
        self.roms = props.roms ?? []
        self.disks = props.disks ?? []
        self.categories = props.categories ?? []
        self.description = props.description
        self.id = props.id
        self.cloneOfId = props.cloneOfId
        self.isDevice = props.isDevice ?? "no"
        self.manufacturer = props.manufacturer
        self.deviceRef = props.deviceRef ?? []
        self.genre = props.genre
        self.dir2datSource = props.dir2datSource
        self.region = props.region
        self.language = props.language
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        isBios = try container.decodeIfPresent(String.self, forKey: .isBios) ?? "no"
        cloneOf = try container.decodeIfPresent(String.self, forKey: .cloneOf)
        romOf = try container.decodeIfPresent(String.self, forKey: .romOf)
        release = try container.decodeIfPresent([Release].self, forKey: .release) ?? []
        roms = try container.decodeIfPresent([ROM].self, forKey: .roms) ?? []
        disks = try container.decodeIfPresent([Disk].self, forKey: .disks) ?? []
        if let categories = try container.decodeIfPresent([String].self, forKey: .categories) {
            self.categories = categories
        } else if let category = try container.decodeIfPresent(String.self, forKey: .categories) {
            self.categories = [category]
        } else {
            self.categories = []
        }
        description = try container.decodeIfPresent(String.self, forKey: .description)
        id = try container.decodeIfPresent(String.self, forKey: .id)
        cloneOfId = try container.decodeIfPresent(String.self, forKey: .cloneOfId)
        isDevice = try container.decodeIfPresent(String.self, forKey: .isDevice) ?? "no"
        manufacturer = try container.decodeIfPresent(String.self, forKey: .manufacturer)
        deviceRef = try container.decodeIfPresent([DeviceRef].self, forKey: .deviceRef) ?? []
        genre = try container.decodeIfPresent(String.self, forKey: .genre)
        dir2datSource = try container.decodeIfPresent(String.self, forKey: .dir2datSource)
        region = try container.decodeIfPresent(String.self, forKey: .region)
        language = try container.decodeIfPresent(String.self, forKey: .language)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(isBios, forKey: .isBios)
        try container.encodeIfPresent(cloneOf, forKey: .cloneOf)
        try container.encodeIfPresent(romOf, forKey: .romOf)
        try container.encode(release, forKey: .release)
        try container.encode(roms, forKey: .roms)
        try container.encode(disks, forKey: .disks)
        try container.encode(categories, forKey: .categories)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(cloneOfId, forKey: .cloneOfId)
        try container.encode(isDevice, forKey: .isDevice)
        try container.encodeIfPresent(manufacturer, forKey: .manufacturer)
        try container.encode(deviceRef, forKey: .deviceRef)
        try container.encodeIfPresent(genre, forKey: .genre)
        try container.encodeIfPresent(dir2datSource, forKey: .dir2datSource)
        try container.encodeIfPresent(region, forKey: .region)
        try container.encodeIfPresent(language, forKey: .language)
    }

    public func toXmlDatObj(parentNames: Set<String>) -> [String: Any] {
        var attrs: [String: Any] = ["name": name]
        if getIsBios() { attrs["isbios"] = "yes" }
        if let cloneOf, parentNames.contains(cloneOf) { attrs["cloneof"] = cloneOf }
        if let romOf, parentNames.contains(romOf) { attrs["romof"] = romOf }
        if let id { attrs["id"] = id }
        if let cloneOfId { attrs["cloneofid"] = cloneOfId }
        if getIsDevice() { attrs["isdevice"] = "yes" }
        var obj: [String: Any] = ["$": attrs]
        if let dir2datSource { obj["xml_comment"] = dir2datSource }
        if let description { obj["description"] = ["_": description] }
        obj["category"] = getCategories().map { ["_": $0] }
        if let manufacturer { obj["manufacturer"] = ["_": manufacturer] }
        obj["release"] = getReleases().map { $0.toXmlDatObj() }
        obj["rom"] = getRoms().map { $0.toXmlDatObj() }
        obj["disk"] = getDisks().map { $0.toXmlDatObj() }
        return obj
    }

    public func getName() -> String { name }
    public func getCategories() -> [String] { categories }
    public func getIsBios() -> Bool { isBios == "yes" || Game.matches(Game.biosRegex, in: name) }
    public func getIsDevice() -> Bool { isDevice == "yes" }
    public func getDeviceRefs() -> [DeviceRef] { deviceRef }
    public func getGenre() -> String? { genre }
    public func getReleases() -> [Release] { release }
    public func getRoms() -> [ROM] { roms }
    public func getDisks() -> [Disk] { disks }
    public func getCloneOf() -> String? { cloneOf }
    public func getRomOf() -> String? { romOf }
    public func getId() -> String? { id }
    public func getCloneOfId() -> String? { cloneOfId }

    public func getRevision() -> Int {
        if let match = Game.firstMatch(Game.revisionNumberRegex, in: name),
           match.numberOfRanges >= 3,
           let rev = Double((name as NSString).substring(with: match.range(at: 2))) {
            return Int(rev)
        }
        if let match = Game.firstMatch(Game.revisionLetterRegex, in: name),
           match.numberOfRanges >= 2 {
            let letter = (name as NSString).substring(with: match.range(at: 1))
            if let scalar = letter.unicodeScalars.first {
                return Int(scalar.value) - Int(Character("A").asciiValue!) + 1
            }
        }
        if let match = Game.firstMatch(Game.tosecVersionRegex, in: name),
           match.numberOfRanges >= 2,
           let ver = Double((name as NSString).substring(with: match.range(at: 1))) {
            return Int(ver)
        }
        if let match = Game.firstMatch(Game.ringCodeRegex, in: name),
           match.numberOfRanges >= 2 {
            let code = (name as NSString).substring(with: match.range(at: 1))
            if code.isEmpty { return 1 }
            if let num = Int(code) { return num }
        }
        return 0
    }

    public func isAftermarket() -> Bool { Game.matches(Game.aftermarketRegex, in: name) }
    public func isAlpha() -> Bool { Game.matches(Game.alphaRegex, in: name) }
    public func isAlternate() -> Bool { Game.matches(Game.alternateRegex, in: name) }
    public func isBad() -> Bool {
        if Game.matches(Game.badRegex, in: name) { return true }
        if isVerified() { return false }
        return name.contains("[c]") || name.contains("[x]")
    }
    public func isBeta() -> Bool { Game.matches(Game.betaRegex, in: name) }
    public func isBootleg() -> Bool { manufacturer?.lowercased().contains("bootleg") ?? false }
    public func isCracked() -> Bool { Game.matches(Game.crackedRegex, in: name) }
    public func isDebug() -> Bool { Game.matches(Game.debugRegex, in: name) }
    public func isDemo() -> Bool {
        Game.matches(Game.demoRegex, in: name) || getCategories().contains { $0.lowercased() == "demos" }
    }
    public func isEnhancementChip() -> Bool { Game.matches(Game.enhancementChipRegex, in: name) }
    public func isFixed() -> Bool { Game.matches(Game.fixedRegex, in: name) }
    public func isHomebrew() -> Bool { Game.matches(Game.homebrewRegex, in: name) }
    public func isMIA() -> Bool { Game.matches(Game.miaRegex, in: name) }
    public func isOverdump() -> Bool { Game.matches(Game.overdumpRegex, in: name) }
    public func isPendingDump() -> Bool { name.contains("[!p]") }
    public func isPirated() -> Bool { Game.matches(Game.piratedParenRegex, in: name) || Game.matches(Game.piratedBracketRegex, in: name) }
    public func isProgram() -> Bool {
        Game.matches(Game.programRegex, in: name) || getCategories().contains { $0.lowercased() == "applications" }
    }
    public func isPrototype() -> Bool {
        Game.matches(Game.prototypeRegex, in: name) || getCategories().contains { $0.lowercased() == "preproduction" }
    }
    public func isSample() -> Bool { Game.matches(Game.sampleRegex, in: name) }
    public func isTranslated() -> Bool { Game.matches(Game.translatedRegex, in: name) }
    public func isUnlicensed() -> Bool { Game.matches(Game.unlicensedRegex, in: name) }
    public func isVerified() -> Bool { name.contains("[!]") }
    public func hasBungFix() -> Bool { Game.matches(Game.bungFixRegex, in: name) }
    public func hasHack() -> Bool {
        Game.matches(Game.hackParenRegex, in: name) || Game.matches(Game.hackBracketRegex, in: name) ||
        (manufacturer?.lowercased().contains("hack") ?? false)
    }
    public func hasTrainer() -> Bool { Game.matches(Game.trainerRegex, in: name) }

    public func isRetail() -> Bool {
        !isDebug() && !isDemo() && !isBeta() && !isSample() && !isPrototype() && !isProgram() &&
        !isAftermarket() && !isHomebrew() && !isBad() && !isAlpha() && !isBootleg() && !isCracked() &&
        !isEnhancementChip() && !isFixed() && !isMIA() && !isOverdump() && !isPendingDump() &&
        !isPirated() && !isTranslated() && !hasBungFix() && !hasHack() && !hasTrainer()
    }

    public func getGameType() -> GameType {
        if getIsBios() { return .bios }
        if isVerified() { return .retail }
        if isAftermarket() { return .aftermarket }
        if isAlpha() { return .alpha }
        if isBad() { return .bad }
        if isBeta() { return .beta }
        if isCracked() { return .cracked }
        if isDebug() { return .debug }
        if isDemo() { return .demo }
        if getIsDevice() { return .device }
        if isFixed() { return .fixed }
        if hasHack() { return .hacked }
        if isHomebrew() { return .homebrew }
        if isOverdump() { return .overdump }
        if isPendingDump() { return .pendingDump }
        if isPirated() { return .pirated }
        if isProgram() { return .program }
        if isPrototype() { return .prototype }
        if isSample() { return .sample }
        if hasTrainer() { return .trained }
        if isTranslated() { return .translated }
        if isUnlicensed() { return .unlicensed }
        return .retail
    }

    public func isParent() -> Bool { !isClone() }
    public func isClone() -> Bool { getCloneOf() != nil || getCloneOfId() != nil }

    public func getRegions() -> [String] {
        if let region { return [region] }
        if let match = Game.firstMatch(Game.longRegionsRegex, in: name), match.numberOfRanges >= 2 {
            let group = (name as NSString).substring(with: match.range(at: 1)).lowercased()
            return group.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                .compactMap { part in
                    Internationalization.regionOptions.first { $0.long.lowercased() == part }?.region
                }
        }
        for opt in Internationalization.regionOptions {
            if let regex = opt.regex, Game.matches(regex, in: name) {
                return [opt.region.uppercased()]
            }
        }
        let releaseRegions = getReleases().map { $0.getRegion() }
        if !releaseRegions.isEmpty { return releaseRegions }
        return []
    }

    public func getLanguages() -> [String] {
        if let language { return [language] }
        let short = getTwoLetterLanguagesFromName()
        if !short.isEmpty { return short }
        let long = getThreeLetterLanguagesFromName()
        if !long.isEmpty { return long }
        let releaseLangs = getReleases().compactMap(\.language)
        if !releaseLangs.isEmpty { return releaseLangs }
        return getLanguagesFromRegions()
    }

    private func getTwoLetterLanguagesFromName() -> [String] {
        guard let match = Game.firstMatch(Game.twoLetterLanguageRegex, in: name),
              match.numberOfRanges >= 2 else { return [] }
        let raw = (name as NSString).substring(with: match.range(at: 1))
        let parsed = raw.replacingOccurrences(of: #"-[a-zA-Z]+$"#, with: "", options: .regularExpression)
            .split(whereSeparator: { ",+".contains($0) })
            .map { String($0).uppercased() }
            .filter { Internationalization.languages.contains($0) }
        return Array(Set(parsed)).sorted()
    }

    private func getThreeLetterLanguagesFromName() -> [String] {
        guard let match = Game.firstMatch(Game.threeLetterLanguageRegex, in: name),
              match.numberOfRanges >= 2 else { return [] }
        let raw = (name as NSString).substring(with: match.range(at: 1))
        let parsed = raw.split(separator: "-")
            .map { String($0).uppercased() }
            .compactMap { lang in
                Internationalization.languageOptions.first {
                    $0.long?.uppercased() == lang || $0.short.uppercased() == lang
                }?.short
            }
            .filter { Internationalization.languages.contains($0) }
        return Array(Set(parsed)).sorted()
    }

    private func getLanguagesFromRegions() -> [String] {
        getRegions().compactMap { region in
            Internationalization.regionOptions.first { $0.region == region }?.language.uppercased()
        }
    }

    open func withProps(_ props: GameProps) -> Game {
        Game(GameProps(
            name: props.name ?? name,
            isBios: props.isBios ?? isBios,
            cloneOf: props.cloneOf ?? cloneOf,
            romOf: props.romOf ?? romOf,
            release: props.release ?? release,
            roms: props.roms ?? roms,
            disks: props.disks ?? disks,
            categories: props.categories ?? categories,
            description: props.description ?? description,
            id: props.id ?? id,
            cloneOfId: props.cloneOfId ?? cloneOfId,
            isDevice: props.isDevice ?? isDevice,
            manufacturer: props.manufacturer ?? manufacturer,
            deviceRef: props.deviceRef ?? deviceRef,
            genre: props.genre ?? genre,
            dir2datSource: props.dir2datSource ?? dir2datSource,
            region: props.region ?? region,
            language: props.language ?? language
        ))
    }

    public func hashCode() -> String {
        let romHashes = getRoms().map { $0.hashCode() }.sorted()
        return "\(getName())|\(romHashes.joined(separator: ","))"
    }

    public func equals(_ other: Game) -> Bool {
        getName() == other.getName() &&
        getReleases().count == other.getReleases().count &&
        getRoms().count == other.getRoms().count
    }

    // MARK: - Regex helpers

    public static func matches(_ regex: NSRegularExpression, in string: String) -> Bool {
        firstMatch(regex, in: string) != nil
    }

    public static func firstMatch(_ regex: NSRegularExpression, in string: String) -> NSTextCheckingResult? {
        let range = NSRange(string.startIndex..., in: string)
        return regex.firstMatch(in: string, options: [], range: range)
    }
}
