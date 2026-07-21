import Foundation
import Testing

@testable import IgirCore

@Suite("StatusGeneratorTests")
struct StatusGeneratorTests {
    private static let gameNameNoRoms = "no roms"
    private static let gameNameBios = "bios"
    private static let gameNamePrototype = "game prototype (proto)"
    private static let gameNameSingleRom = "game with single rom"
    private static let gameNameMultipleRoms = "game with multiple roms"
    private static let gameNameDevice = "device"

    private static let games: [Game] = [
        Game(GameProps(name: gameNameNoRoms)),
        Game(GameProps(
            name: gameNameBios,
            isBios: "yes",
            roms: [ROM(ROMProps(name: "bios.rom", size: 123, crc32: "11111111"))]
        )),
        Game(GameProps(
            name: gameNamePrototype,
            cloneOf: gameNameSingleRom,
            roms: [ROM(ROMProps(name: "game prototype (proto).rom", size: 123, crc32: "22222222"))]
        )),
        Game(GameProps(
            name: gameNameSingleRom,
            roms: [ROM(ROMProps(name: "game.rom", size: 123, crc32: "33333333"))]
        )),
        Game(GameProps(
            name: gameNameMultipleRoms,
            roms: [
                ROM(ROMProps(name: "one.rom", size: 123, crc32: "44444444")),
                ROM(ROMProps(name: "two.rom", size: 123, crc32: "55555555")),
            ]
        )),
        Game(GameProps(name: gameNameDevice, isDevice: "yes")),
    ]

    private static let dummyDat = LogiqxDAT(LogiqxDATProps(
        header: Header(HeaderProps(name: "dat")),
        games: games
    ))

    /// Force `usingDats()` true (mirrors TS `dat: ['']`).
    private static func defaultOptions(_ mutate: (inout OptionsProps) -> Void = { _ in }) -> Options {
        ModuleTestSupport.options {
            $0.dat = [""]
            mutate(&$0)
        }
    }

    // MARK: - toConsole / no candidates

    @Test
    func printsGamesWithoutRomsAsFoundWhenSingleFalse() {
        let options = Self.defaultOptions {
            $0.single = false
            $0.preferParent = true
        }
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar())
            .prefer(Self.dummyDat)
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: preferred, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "2/6 games, 0/1 BIOSes, 1/1 devices, 2/5 retail releases found")
    }

    @Test
    func doesNotPrintBiosCountWhenNoBios() {
        let options = Self.defaultOptions { $0.noBios = true }
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: Self.dummyDat, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "2/6 games, 1/1 devices, 2/5 retail releases found")
    }

    @Test
    func onlyPrintsBiosCountWhenOnlyBios() {
        let options = Self.defaultOptions { $0.onlyBios = true }
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: Self.dummyDat, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "0/1 BIOSes found")
    }

    @Test
    func doesNotPrintDeviceCountWhenNoDevice() {
        let options = Self.defaultOptions { $0.noDevice = true }
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: Self.dummyDat, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "2/6 games, 0/1 BIOSes, 2/5 retail releases found")
    }

    @Test
    func onlyPrintsDeviceCountWhenOnlyDevice() {
        let options = Self.defaultOptions { $0.onlyDevice = true }
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: Self.dummyDat, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "1/1 devices found")
    }

    @Test
    func printsGamesWithoutRomsAsFoundWhenSingleTrue() {
        let options = Self.defaultOptions {
            $0.single = true
            $0.preferParent = true
        }
        let preferred = DatPreferer(options: options, progressBar: ModuleTestSupport.progressBar())
            .prefer(Self.dummyDat)
        let status = StatusGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: preferred, candidates: [])
        #expect(stripAnsi(status.toConsole(options: options)) == "2/5 games, 0/1 BIOSes, 1/1 devices, 2/5 retail releases found")
    }

    // SKIPPED: remaining TS cases need CandidateGenerator + ROMIndexer fixture wiring
    // (partially missing / all found / CSV export / patched / disk / archive paths).
}
