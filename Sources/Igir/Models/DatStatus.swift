import Foundation

public enum GameStatus: Int, Sendable {
    case found = 1
    case incomplete = 2
    case missing = 3
    case duplicate = 4
    case unused = 5
    case deleted = 6

    public var name: String {
        switch self {
        case .found: "FOUND"
        case .incomplete: "INCOMPLETE"
        case .missing: "MISSING"
        case .duplicate: "DUPLICATE"
        case .unused: "UNUSED"
        case .deleted: "DELETED"
        }
    }
}

enum ROMType: String {
    case game = "games"
    case bios = "BIOSes"
    case device = "devices"
    case retail = "retail releases"
    case patched = "patched games"
}

public final class DATStatus: @unchecked Sendable {
    private let dat: any DAT
    private var allRomTypesToGames: [ROMType: [Game]] = [:]
    private var foundRomTypesToCandidates: [ROMType: [WriteCandidate?]] = [:]
    private var incompleteRomTypesToCandidates: [ROMType: [WriteCandidate]] = [:]

    public init(options: Options, dat: any DAT, candidates: [WriteCandidate]) {
        self.dat = dat
        var indexed: [String: [WriteCandidate]] = [:]
        for c in candidates {
            indexed[c.getGame().hashCode(), default: []].append(c)
        }

        for game in dat.getGames() {
            pushValueIntoMap(&allRomTypesToGames, game: game, value: game)
            let expected = Self.getExpectedFileCount(game: game, options: options)
            let gameCandidates = indexed[game.hashCode()]
            if gameCandidates != nil || expected == 0 {
                let candidate = gameCandidates?.first
                if let candidate, candidate.getRomsWithFiles().count != expected {
                    append(&incompleteRomTypesToCandidates, .game, candidate)
                    continue
                }
                append(&foundRomTypesToCandidates, .game, candidate)
            }
        }

        for candidate in candidates where candidate.isPatched() {
            append(&allRomTypesToGames, .patched, candidate.getGame())
            append(&foundRomTypesToCandidates, .patched, candidate)
        }
    }

    private static func getExpectedFileCount(game: Game, options: Options) -> Int {
        game.getRoms().count + (options.getExcludeDisks() ? 0 : game.getDisks().count)
    }

    private func pushValueIntoMap(_ map: inout [ROMType: [Game]], game: Game, value: Game) {
        append(&map, .game, value)
        if game.getIsBios() { append(&map, .bios, value) }
        if game.getIsDevice() { append(&map, .device, value) }
        if game.isRetail() { append(&map, .retail, value) }
    }

    private func append<T>(_ map: inout [ROMType: [T]], _ type: ROMType, _ value: T) {
        map[type, default: []].append(value)
    }

    public func getDATName() -> String { dat.getName() }

    public func getInputFiles() -> [File] {
        (foundRomTypesToCandidates.values.flatMap { $0 } + incompleteRomTypesToCandidates.values.flatMap { $0 })
            .compactMap { $0 }
            .flatMap { $0.getRomsWithFiles() }
            .map { $0.getInputFile() }
    }

    public func anyGamesFound(options: Options) -> Bool {
        Self.getAllowedTypes(options).contains { type in
            (foundRomTypesToCandidates[type]?.count ?? 0) > 0
        }
    }

    public func toConsole(options: Options) -> String {
        let parts = Self.getAllowedTypes(options).compactMap { type -> String? in
            guard let all = allRomTypesToGames[type], !all.isEmpty else { return nil }
            let found = foundRomTypesToCandidates[type]?.compactMap { $0 }.count ?? 0
            if !options.usingDats() {
                return "\(IntlUtil.toLocaleString(found)) \(type.rawValue)"
            }
            if type == .patched {
                return ConsoleColor.format("\(IntlUtil.toLocaleString(all.count)) \(type.rawValue)", percentage: 100)
            }
            let pct = Double(found) / Double(all.count) * 100
            return ConsoleColor.format("\(IntlUtil.toLocaleString(found))/\(IntlUtil.toLocaleString(all.count)) \(type.rawValue)", percentage: pct)
        }
        let verb = options.shouldWrite() ? "written" : "found"
        return parts.joined(separator: ", ") + " \(verb)"
    }

    public func toCsv(options: Options) async throws -> String {
        let found = Self.getValuesForAllowedTypes(options, foundRomTypesToCandidates.compactMapValues { $0.compactMap { $0 } })
        let incomplete = Self.getValuesForAllowedTypes(options, incompleteRomTypesToCandidates)
        let allGames = Self.getValuesForAllowedTypes(options, allRomTypesToGames)
            .uniqued(by: { $0.hashCode() })
            .sorted { $0.getName() < $1.getName() }
        let rows = allGames.map { game -> [String] in
            var status = GameStatus.missing
            let inc = incomplete.first { $0.getGame().equals(game) }
            if inc != nil { status = .incomplete }
            let foundC = found.first { $0.getGame().equals(game) }
            if foundC != nil || Self.getExpectedFileCount(game: game, options: options) == 0 { status = .found }
            let paths = ((inc?.getRomsWithFiles() ?? []) + (foundC?.getRomsWithFiles() ?? []))
                .map { options.shouldWrite() ? $0.getOutputFile() : $0.getInputFile() }
                .map { $0.getFilePath() }
            var uniquePaths: [String] = []
            var seen = Set<String>()
            for p in paths where seen.insert(p).inserted { uniquePaths.append(p) }
            return Self.buildCsvRow(
                datName: getDATName(), gameName: game.getName(), status: status, filePaths: uniquePaths,
                isPatched: foundC?.isPatched() ?? false, isBios: game.getIsBios(), isRetail: game.isRetail(),
                isUnlicensed: game.isUnlicensed(), isDebug: game.isDebug(), isDemo: game.isDemo(),
                isBeta: game.isBeta(), isSample: game.isSample(), isPrototype: game.isPrototype(),
                isProgram: game.isProgram(), isAftermarket: game.isAftermarket(), isHomebrew: game.isHomebrew(),
                isBad: game.isBad()
            )
        }
        return try await CSVExporter.writeToString(rows: rows, headers: [
            "DAT Name", "Game Name", "Status", "ROM Files", "Patched", "BIOS", "Retail Release",
            "Unlicensed", "Debug", "Demo", "Beta", "Sample", "Prototype", "Program",
            "Aftermarket", "Homebrew", "Bad",
        ])
    }

    public static func filesToCsv(filePaths: [String], status: GameStatus) async throws -> String {
        let rows = filePaths.map { buildCsvRow(datName: "", gameName: "", status: status, filePaths: [$0]) }
        return try await CSVExporter.writeToString(rows: rows)
    }

    private static func buildCsvRow(
        datName: String, gameName: String, status: GameStatus, filePaths: [String] = [],
        isPatched: Bool = false, isBios: Bool = false, isRetail: Bool = false,
        isUnlicensed: Bool = false, isDebug: Bool = false, isDemo: Bool = false,
        isBeta: Bool = false, isSample: Bool = false, isPrototype: Bool = false,
        isTest: Bool = false, isAftermarket: Bool = false, isHomebrew: Bool = false, isBad: Bool = false
    ) -> [String] {
        [
            datName, gameName, status.name, filePaths.joined(separator: "|"),
            String(isPatched), String(isBios), String(isRetail), String(isUnlicensed),
            String(isDebug), String(isDemo), String(isBeta), String(isSample),
            String(isPrototype), String(isTest), String(isAftermarket), String(isHomebrew), String(isBad),
        ]
    }

    private static func getValuesForAllowedTypes<T>(_ options: Options, _ map: [ROMType: [T]]) -> [T] {
        var seen = Set<String>()
        var result: [T] = []
        for type in getAllowedTypes(options) {
            for value in map[type] ?? [] {
                let key = "\(value)"
                if seen.insert(key).inserted {
                    result.append(value)
                }
            }
        }
        return result.sorted { "\($0)" < "\($1)" }
    }

    private static func getAllowedTypes(_ options: Options) -> [ROMType] {
        var types: [ROMType] = []
        if !options.getOnlyBios() && !options.getOnlyDevice() && !options.getOnlyRetail() { types.append(.game) }
        if options.getOnlyBios() || (!options.getNoBios() && !options.getOnlyDevice()) { types.append(.bios) }
        if options.getOnlyDevice() || (!options.getOnlyBios() && !options.getNoDevice()) { types.append(.device) }
        if options.getOnlyRetail() || (!options.getOnlyBios() && !options.getOnlyDevice()) { types.append(.retail) }
        types.append(.patched)
        return types
    }
}

private extension Array {
    func uniqued<T: Hashable>(by key: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(key($0)).inserted }
    }
}

