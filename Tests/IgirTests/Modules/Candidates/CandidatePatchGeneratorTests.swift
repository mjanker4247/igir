import Foundation
import Testing

@testable import IgirCore

@Suite("CandidatePatchGeneratorTests")
struct CandidatePatchGeneratorTests {
    @Test
    func doesNothingWithNoCandidates() {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = CandidatePatchGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: dat, candidates: [], patches: [])
        #expect(result.isEmpty)
    }

    @Test
    func doesNothingWithNoPatches() async throws {
        let options = Options()
        let game = Game(GameProps(name: "Game"))
        let rom = ROM(ROMProps(name: "game.rom", size: 1, crc32: "12345678"))
        let file = try await rom.toFile()
        let candidates = [WriteCandidate(game: game, romsWithFiles: [
            ROMWithFiles(rom: rom, inputFile: file, outputFile: file),
        ])]
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(), games: [game]))
        let result = CandidatePatchGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(dat: dat, candidates: candidates, patches: [])
        #expect(result.count == candidates.count)
    }

    // SKIPPED: TS CRC-matching IPS/BPS patch generation cases (~350 LOC) needing PatchFactory fixtures.
}
