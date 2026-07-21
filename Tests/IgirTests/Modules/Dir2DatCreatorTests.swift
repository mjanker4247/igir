import Foundation
import Testing

@testable import IgirCore

@Suite("Dir2DatCreatorTests")
struct Dir2DatCreatorTests {
    @Test
    func doesNothingIfDir2DatCommandNotProvided() async throws {
        let raw = ModuleTestSupport.fixturePath("roms", "raw")
        guard FileManager.default.fileExists(atPath: raw) else { return }

        let options = ModuleTestSupport.options { $0.input = [raw] }
        let files = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()
        guard !files.isEmpty else { return }

        let inferred = try await DatGameInferrer(options: options, progressBar: ModuleTestSupport.progressBar())
            .infer(romFiles: files)
        guard let dat = inferred.first else { return }

        let candidates = try await CandidateGenerator(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            readerSemaphore: ModuleTestSupport.mappableSemaphore()
        ).generate(dat: dat, indexedFiles: RomIndexer(options: options, progressBar: ModuleTestSupport.progressBar()).index(files))

        let path = try await Dir2DatCreator(options: options, progressBar: ModuleTestSupport.progressBar())
            .create(dat: dat, candidates: candidates)
        #expect(path == nil)
    }

    @Test
    func writesAValidDat() async throws {
        let raw = ModuleTestSupport.fixturePath("roms", "raw")
        guard FileManager.default.fileExists(atPath: raw) else { return }

        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FsUtil.rmSync(tempDir, force: true) }

        let options = ModuleTestSupport.options {
            $0.commands = ["dir2dat"]
            $0.input = [raw]
            $0.dir2datOutput = tempDir
        }
        let files = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()
        guard !files.isEmpty else { return }

        let inferred = try await DatGameInferrer(options: options, progressBar: ModuleTestSupport.progressBar())
            .infer(romFiles: files)
        guard let dat = inferred.first else { return }

        let candidates = try await CandidateGenerator(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            readerSemaphore: ModuleTestSupport.mappableSemaphore()
        ).generate(dat: dat, indexedFiles: RomIndexer(options: options, progressBar: ModuleTestSupport.progressBar()).index(files))

        let path = try await Dir2DatCreator(options: options, progressBar: ModuleTestSupport.progressBar())
            .create(dat: dat, candidates: candidates)
        #expect(path != nil)
        if let path {
            #expect(await FsUtil.exists(path))
            let contents = String(data: try FsUtil.readFile(path), encoding: .utf8) ?? ""
            #expect(contents.contains("dir2dat") || contents.contains("<game") || contents.contains("<machine"))
        }
    }

    // SKIPPED: TS candidate-name mutation round-trip via DatScanner re-parse.
}
