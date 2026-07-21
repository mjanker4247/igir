import Foundation
import Testing

@testable import IgirCore

@Suite("DatCombinerTests")
struct DatCombinerTests {
    private static let gameCount = 100

    private static func generateDummyDats(_ count: Int) -> [any DAT] {
        (0..<count).map { datIndex in
            LogiqxDAT(LogiqxDATProps(
                header: Header(HeaderProps(name: "DAT \(datIndex)")),
                games: (0..<gameCount).map { Game(GameProps(name: "Game \($0)")) }
            ))
        }
    }

    @Test
    func doesNothingWithNoDats() {
        let combined = DatCombiner(progressBar: ModuleTestSupport.progressBar()).combine([])
        #expect(combined.getGames().isEmpty)
    }

    @Test(arguments: [1, 10, 100])
    func combinesAnyNumberOfDats(datCount: Int) {
        let dats = Self.generateDummyDats(datCount)
        let combined = DatCombiner(progressBar: ModuleTestSupport.progressBar()).combine(dats)

        #expect(combined.getGames().count == Self.gameCount)

        let expectedNames = Set(dats.flatMap { $0.getGames().map { $0.getName() } })
        let actualNames = Set(combined.getGames().map { $0.getName() })
        #expect(actualNames == expectedNames)
    }

    @Test
    func isNotMameWhenNoSourceDatIsMame() {
        let combined = DatCombiner(progressBar: ModuleTestSupport.progressBar())
            .combine(Self.generateDummyDats(3))
        #expect(combined.isMame() == false)
    }

    @Test
    func isMameWhenAnySourceDatIsMame() {
        let dats: [any DAT] = [
            LogiqxDAT(LogiqxDATProps(
                header: Header(HeaderProps(name: "Logiqx")),
                games: [Game(GameProps(name: "Logiqx Game"))]
            )),
            MameDAT(MameDATProps(
                machine: [Game(GameProps(name: "MAME Machine"))]
            )),
        ]
        let combined = DatCombiner(progressBar: ModuleTestSupport.progressBar()).combine(dats)

        #expect(combined.isMame() == true)
        let names = combined.getGames().map { $0.getName() }.sorted()
        #expect(names == ["Logiqx Game", "MAME Machine"])
    }
}
