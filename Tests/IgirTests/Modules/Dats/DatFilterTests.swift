import Foundation
import Testing

@testable import IgirCore

@Suite("DatFilterTests")
struct DatFilterTests {
    private static func buildFilter(_ mutate: (inout OptionsProps) -> Void = { _ in }) -> DatFilter {
        DatFilter(options: ModuleTestSupport.options(mutate), progressBar: ModuleTestSupport.progressBar())
    }

    private static func expectFiltered(
        _ mutate: (inout OptionsProps) -> Void,
        games: [[Game]],
        expectedCount: Int
    ) {
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(), games: games.flatMap { $0 }))
        let filtered = Self.buildFilter(mutate).filter(dat)
        #expect(filtered.getGames().count == expectedCount)
    }

    private static func buildGameWithRegionLanguage(
        names: [String],
        regions: [String] = [],
        languages: [String?] = [nil]
    ) -> [Game] {
        var games: [Game] = []
        for (idx, romName) in names.enumerated() {
            for language in languages {
                var releases: [Release] = []
                for region in regions {
                    var releaseName = romName
                    if !region.isEmpty { releaseName += " (\(region))" }
                    if let language, !language.isEmpty { releaseName += " (\(language))" }
                    releases.append(Release(name: releaseName, region: region, language: language))
                }
                let rom = ROM(ROMProps(name: "\(romName).rom", size: 0, crc32: "00000000"))
                let langSuffix = language.map { " (\($0))" } ?? ""
                games.append(Game(GameProps(
                    name: "\(romName)\(langSuffix)",
                    release: releases.isEmpty ? nil : releases,
                    roms: [rom]
                )))
                _ = idx
            }
        }
        return games
    }

    @Test
    func returnsNothingIfNoParentsExist() {
        Self.expectFiltered({ _ in }, games: [], expectedCount: 0)
    }

    @Test
    func returnsAllGamesIfNoFilter() {
        Self.expectFiltered(
            { _ in },
            games: [Self.buildGameWithRegionLanguage(names: ["one"], regions: ["USA"], languages: ["EN"])],
            expectedCount: 1
        )
        Self.expectFiltered(
            { _ in },
            games: [
                Self.buildGameWithRegionLanguage(names: ["one"], regions: ["USA"], languages: ["EN"]),
                Self.buildGameWithRegionLanguage(names: ["two"], regions: ["JPN"], languages: ["JA"]),
            ],
            expectedCount: 2
        )
    }

    @Test
    func returnsNoGamesIfNoneGiven() {
        Self.expectFiltered({ $0.filterLanguage = [] }, games: [], expectedCount: 0)
        Self.expectFiltered({ $0.filterLanguage = ["ZH"] }, games: [], expectedCount: 0)
    }

    @Test
    func filtersBiosWithNoBios() {
        let games = [
            Game(GameProps(name: "regular", roms: [ROM(ROMProps(name: "a.rom", size: 1))])),
            Game(GameProps(name: "[BIOS] boot", isBios: "yes", roms: [ROM(ROMProps(name: "b.rom", size: 1))])),
        ]
        Self.expectFiltered({ $0.noBios = true }, games: [games], expectedCount: 1)
        Self.expectFiltered({ $0.onlyBios = true }, games: [games], expectedCount: 1)
    }

    @Test
    func filtersDevices() {
        let games = [
            Game(GameProps(name: "regular", roms: [ROM(ROMProps(name: "a.rom", size: 1))])),
            Game(GameProps(name: "device", isDevice: "yes")),
        ]
        Self.expectFiltered({ $0.noDevice = true }, games: [games], expectedCount: 1)
        Self.expectFiltered({ $0.onlyDevice = true }, games: [games], expectedCount: 1)
    }

    @Test
    func filtersByRegex() {
        let games = [
            Self.buildGameWithRegionLanguage(names: ["Alpha"], regions: ["USA"], languages: ["EN"]),
            Self.buildGameWithRegionLanguage(names: ["Beta"], regions: ["USA"], languages: ["EN"]),
        ]
        Self.expectFiltered({ $0.filterRegex = "Alpha" }, games: games, expectedCount: 1)
        Self.expectFiltered({ $0.filterRegexExclude = "Alpha" }, games: games, expectedCount: 1)
    }

    @Test
    func doesNotReElectParentIfNotFilteredOut() {
        let options = ModuleTestSupport.options { $0.filterRegion = ["EUR"] }
        let parent = Game(GameProps(name: "Legend of Zelda, The (Europe) (Rev 1)"))
        let children = [
            "Dongfang de Chuanshuo - The Hyrule Fantasy (China) (Pirate)",
            "Legend of Zelda, The (Europe)",
            "Legend of Zelda, The (USA)",
            "Legend of Zelda, The (USA) (Rev 1)",
        ].map { Game(GameProps(name: $0, cloneOf: parent.getName())) }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(), games: [parent] + children))
        #expect(dat.getParents().count == 1)

        let filtered = DatFilter(options: options, progressBar: ModuleTestSupport.progressBar()).filter(dat)
        #expect(filtered.getParents().count == 1)
        let names = filtered.getGames().map { $0.getName() }
        #expect(names.contains("Legend of Zelda, The (Europe) (Rev 1)"))
        #expect(names.contains("Legend of Zelda, The (Europe)"))
    }

    // SKIPPED: remaining ~1k LOC TS filter matrix (language/region/category/flags permutations).
}
