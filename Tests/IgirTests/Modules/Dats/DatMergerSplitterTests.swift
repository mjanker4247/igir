import Foundation
import Testing

@testable import IgirCore

// SKIPPED: datMergerSplitter.test.ts is ~9.5k LOC — too large for a faithful unit port.
// Port targeted merge-mode cases here only when DatMergerSplitter API stabilizes.
@Suite("DatMergerSplitterTests")
struct DatMergerSplitterTests {
    @Test
    func doesNothingWhenMergeRomsUnset() {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "parent", roms: [ROM(ROMProps(name: "a.rom", size: 1))])),
                Game(GameProps(name: "child", cloneOf: "parent", roms: [ROM(ROMProps(name: "b.rom", size: 1))])),
            ]
        ))
        let result = DatMergerSplitter(options: options, progressBar: ModuleTestSupport.progressBar()).merge(dat)
        #expect(result.getGames().count == dat.getGames().count)
    }

    @Test
    func doesNothingWithEmptyDat() {
        var props = OptionsProps()
        props.mergeRoms = "split"
        let options = Options(props)
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = DatMergerSplitter(options: options, progressBar: ModuleTestSupport.progressBar()).merge(dat)
        #expect(result.getGames().isEmpty)
    }
}
