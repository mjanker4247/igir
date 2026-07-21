import Foundation
import Testing

@testable import IgirCore

@Suite("DatPrefererTests")
struct DatPrefererTests {
    private static let testGameWarlocked: [Game] = [
        Game(GameProps(
            name: "Warlocked (USA)",
            release: [Release(name: "Warlocked (USA)", region: "USA")],
            roms: [ROM(ROMProps(name: "Warlocked (USA).gbc", size: 2_097_152))],
            description: "Warlocked (USA)"
        )),
    ]

    private static let testGameAdvanceWars: [Game] = [
        Game(GameProps(
            name: "Advance Wars (Europe) (En,Fr,De,Es)",
            release: [Release(name: "Advance Wars (Europe) (En,Fr,De,Es)", region: "EUR")],
            roms: [ROM(ROMProps(name: "Advance Wars (Europe) (En,Fr,De,Es).gba", size: 8_388_608))],
            description: "Advance Wars (Europe) (En,Fr,De,Es)"
        )),
        Game(GameProps(
            name: "Advance Wars (USA)",
            cloneOf: "Advance Wars (Europe) (En,Fr,De,Es)",
            roms: [ROM(ROMProps(name: "Advance Wars (USA).gba", size: 4_194_304))],
            description: "Advance Wars (USA)"
        )),
        Game(GameProps(
            name: "Advance Wars (USA) (Rev 1)",
            cloneOf: "Advance Wars (Europe) (En,Fr,De,Es)",
            release: [Release(name: "Advance Wars (USA) (Rev 1)", region: "USA")],
            roms: [ROM(ROMProps(name: "Advance Wars (USA) (Rev 1).gba", size: 4_194_304))],
            description: "Advance Wars (USA) (Rev 1)"
        )),
    ]

    @Test(arguments: [true, false])
    func returnsNothingWithNoParents(single: Bool) {
        let options = ModuleTestSupport.options { $0.single = single }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar()).prefer(dat)
        #expect(preferred.getGames().isEmpty)
    }

    @Test
    func doesNothingWhenNotApplying1G1R() {
        let options = ModuleTestSupport.options { $0.single = false }
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: Self.testGameWarlocked + Self.testGameAdvanceWars
        ))
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar()).prefer(dat)
        #expect(preferred.getGames().count == dat.getGames().count)
    }

    @Test
    func prefersOneGamePerParentWhenSingle() {
        let options = ModuleTestSupport.options { $0.single = true }
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: Self.testGameWarlocked + Self.testGameAdvanceWars
        ))
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar()).prefer(dat)
        #expect(preferred.getGames().count == dat.getParents().count)
        #expect(preferred.getGames().count < dat.getGames().count)
    }

    @Test
    func preferParentKeepsParentWhenPreferParent() {
        let options = ModuleTestSupport.options {
            $0.single = true
            $0.preferParent = true
        }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(), games: Self.testGameAdvanceWars))
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar()).prefer(dat)
        #expect(preferred.getGames().count == 1)
        #expect(preferred.getGames()[0].getName() == "Advance Wars (Europe) (En,Fr,De,Es)")
    }

    // SKIPPED: remaining TS prefer-* matrix (language/region/revision/retail/regex permutations).
}
