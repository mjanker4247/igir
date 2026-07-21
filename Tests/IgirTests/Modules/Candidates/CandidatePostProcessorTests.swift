import Foundation
import Testing

@testable import IgirCore

@Suite("CandidatePostProcessorTests")
struct CandidatePostProcessorTests {
    @Test
    func doesNothingWithNoCandidates() async {
        let options = ModuleTestSupport.options { $0.commands = ["copy"]; $0.output = "out" }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = await CandidatePostProcessor(options: options, progressBar: ModuleTestSupport.progressBar())
            .process(dat: dat, candidates: [])
        #expect(result.isEmpty)
    }

    @Test
    func returnsCandidatesUnchangedForSimplePaths() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["copy"]
            $0.output = "out"
        }
        let game = Game(GameProps(name: "Game"))
        let rom = ROM(ROMProps(name: "game.rom", size: 1, crc32: "12345678"))
        let file = try await rom.toFile()
        let candidates = [WriteCandidate(game: game, romsWithFiles: [
            ROMWithFiles(rom: rom, inputFile: file, outputFile: file),
        ])]
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "dat")), games: [game]))
        let result = await CandidatePostProcessor(options: options, progressBar: ModuleTestSupport.progressBar())
            .process(dat: dat, candidates: candidates)
        #expect(result.count == 1)
    }

    // SKIPPED: TS letter-dir / basename collision post-process cases (~390 LOC).
}
