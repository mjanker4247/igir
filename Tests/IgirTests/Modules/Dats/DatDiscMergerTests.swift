import Foundation
import Testing

@testable import IgirCore

@Suite("DatDiscMergerTests")
struct DatDiscMergerTests {
    @Test
    func doesNothingWhenMergeDiscsDisabled() {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "Game (Disc 1)")),
                Game(GameProps(name: "Game (Disc 2)")),
            ]
        ))
        let result = DatDiscMerger(options: options, progressBar: ModuleTestSupport.progressBar()).merge(dat)
        #expect(result.getGames().count == 2)
    }

    @Test
    func doesNothingWithNoGames() {
        var props = OptionsProps()
        props.mergeDiscs = true
        let options = Options(props)
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = DatDiscMerger(options: options, progressBar: ModuleTestSupport.progressBar()).merge(dat)
        #expect(result.getGames().isEmpty)
    }

    @Test
    func mergesMultiDiscGames() {
        var props = OptionsProps()
        props.mergeDiscs = true
        let options = Options(props)
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(
                    name: "Final Fantasy VII (USA) (Disc 1)",
                    roms: [ROM(ROMProps(name: "ff7-d1.bin", size: 1, crc32: "11111111"))]
                )),
                Game(GameProps(
                    name: "Final Fantasy VII (USA) (Disc 2)",
                    roms: [ROM(ROMProps(name: "ff7-d2.bin", size: 1, crc32: "22222222"))]
                )),
                Game(GameProps(
                    name: "Final Fantasy VII (USA) (Disc 3)",
                    roms: [ROM(ROMProps(name: "ff7-d3.bin", size: 1, crc32: "33333333"))]
                )),
                Game(GameProps(
                    name: "Single Disc Game (USA)",
                    roms: [ROM(ROMProps(name: "single.bin", size: 1, crc32: "44444444"))]
                )),
            ]
        ))
        let result = DatDiscMerger(options: options, progressBar: ModuleTestSupport.progressBar()).merge(dat)
        #expect(result.getGames().count == 2)
    }

    // SKIPPED: remaining TS disc-label variants (CD/Disk/Side/Track) matrix.
}
