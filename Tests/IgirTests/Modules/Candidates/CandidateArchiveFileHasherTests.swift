import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateArchiveFileHasherTests")
struct CandidateArchiveFileHasherTests {
    private static func hasher(_ options: Options) -> CandidateArchiveFileHasher {
        CandidateArchiveFileHasher(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        )
    }

    @Test
    func returnsSameCandidatesWhenHashingNotRequired() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["copy"]
            $0.output = "output"
        }
        let game = Game(GameProps(name: "Test Game"))
        let file = try await File.fileOf(FileProps(filePath: "dummy.rom", size: 0, crc32: "00000000"))
        let rom = ROM(ROMProps(name: "dummy.rom", size: 0))
        let candidates = [WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)])]
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))

        let result = try await Self.hasher(options).hash(dat: dat, candidates: candidates)
        #expect(result.count == 1)
        #expect(result[0].hashCode() == candidates[0].hashCode())
    }

    @Test
    func returnsEmptyArrayForEmptyCandidates() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["copy", "test"]
            $0.output = "output"
        }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = try await Self.hasher(options).hash(dat: dat, candidates: [])
        #expect(result.isEmpty)
    }
}
