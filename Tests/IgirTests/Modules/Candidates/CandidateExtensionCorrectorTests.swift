import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateExtensionCorrectorTests")
struct CandidateExtensionCorrectorTests {
    private static func corrector(_ options: Options) -> CandidateExtensionCorrector {
        CandidateExtensionCorrector(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            readerSemaphore: ModuleTestSupport.mappableSemaphore()
        )
    }

    @Test
    func doesNothingWithNoCandidates() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["copy"]; $0.output = "out" }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = try await Self.corrector(options).correct(dat: dat, candidates: [])
        #expect(result.isEmpty)
    }

    @Test
    func passesThroughWhenNoCorrectionNeeded() async throws {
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
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(), games: [game]))
        let result = try await Self.corrector(options).correct(dat: dat, candidates: candidates)
        #expect(result.count == 1)
    }

    // SKIPPED: TS MIME/extension correction matrix (~350 LOC).
}
