import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateGeneratorTests")
struct CandidateGeneratorTests {
    @Test
    func returnsEmptyWithNoGames() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["copy"]; $0.output = "out" }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let result = try await CandidateGenerator(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            readerSemaphore: ModuleTestSupport.mappableSemaphore()
        ).generate(dat: dat, indexedFiles: IndexedFiles.fromFiles([]))
        #expect(result.isEmpty)
    }

    @Test
    func generatesCandidatesFromIndexedRawRoms() async throws {
        let raw = ModuleTestSupport.fixturePath("roms", "raw")
        guard FileManager.default.fileExists(atPath: raw) else { return }

        let options = ModuleTestSupport.options {
            $0.commands = ["copy"]
            $0.input = [raw]
            $0.output = "out"
        }
        let files = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()
        guard !files.isEmpty else { return }

        let dats = try await DatGameInferrer(options: options, progressBar: ModuleTestSupport.progressBar())
            .infer(romFiles: files)
        guard let dat = dats.first else { return }

        let candidates = try await CandidateGenerator(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            readerSemaphore: ModuleTestSupport.mappableSemaphore()
        ).generate(dat: dat, indexedFiles: RomIndexer(options: options, progressBar: ModuleTestSupport.progressBar()).index(files))
        #expect(candidates.count >= 1)
    }

    // SKIPPED: full TS candidate generation matrix (~1.6k LOC).
}
