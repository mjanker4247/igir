import Foundation
import Testing

@testable import IgirCore

@Suite("DatParentInferrerTests")
struct DatParentInferrerTests {
    @Test
    func doesNothingWithNoGames() {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = DatParentInferrer(options: options, progressBar: ModuleTestSupport.progressBar()).infer(dat)
        #expect(result.getGames().isEmpty)
    }

    @Test
    func skipsWhenDatAlreadyHasParentCloneInfo() {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "Parent")),
                Game(GameProps(name: "Child", cloneOf: "Parent")),
            ]
        ))
        let result = DatParentInferrer(options: options, progressBar: ModuleTestSupport.progressBar()).infer(dat)
        #expect(result.getGames().count == 2)
        #expect(result.getGames().contains { $0.getCloneOf() == "Parent" })
    }

    @Test
    func infersParentsFromSimilarNamesWhenIgnoringExisting() {
        var props = OptionsProps()
        props.datIgnoreParentClone = true
        let options = Options(props)
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "Legend of Zelda, The (USA)")),
                Game(GameProps(name: "Legend of Zelda, The (Europe)")),
                Game(GameProps(name: "Legend of Zelda, The (Japan)")),
                Game(GameProps(name: "Unrelated Game (USA)")),
            ]
        ))
        let result = DatParentInferrer(options: options, progressBar: ModuleTestSupport.progressBar()).infer(dat)
        #expect(result.getParents().count >= 1)
        #expect(result.getGames().count == 4)
    }

    // SKIPPED: remaining TS strip-region/variant grouping edge cases (~400 LOC).
}
