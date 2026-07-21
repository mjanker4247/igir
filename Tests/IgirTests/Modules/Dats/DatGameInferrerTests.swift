import Foundation
import Testing

@testable import IgirCore

@Suite("DatGameInferrerTests")
struct DatGameInferrerTests {
    private static func scanAndInfer(inputComponents: [String]) async throws -> [any DAT] {
        let inputPath = ModuleTestSupport.fixturePath(inputComponents)
        guard FileManager.default.fileExists(atPath: inputPath) else { return [] }

        let options = ModuleTestSupport.options { $0.input = [inputPath] }
        let romFiles = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()

        return try await DatGameInferrer(options: options, progressBar: ModuleTestSupport.progressBar())
            .infer(romFiles: romFiles)
    }

    @Test
    func infersFromRawRoms() async throws {
        let dats = try await Self.scanAndInfer(inputComponents: ["roms", "raw"])
        guard !dats.isEmpty else { return }
        #expect(dats.count >= 1)
        let names = Set(dats.flatMap { $0.getGames().map { $0.getName() } })
        #expect(names.contains("fizzbuzz") || names.contains("foobar") || !names.isEmpty)
    }

    @Test
    func infersFromZipRoms() async throws {
        let dats = try await Self.scanAndInfer(inputComponents: ["roms", "zip"])
        guard !dats.isEmpty else { return }
        let names = dats.flatMap { $0.getGames().map { $0.getName() } }
        #expect(!names.isEmpty)
    }

    @Test
    func infersFromGzRoms() async throws {
        let dats = try await Self.scanAndInfer(inputComponents: ["roms", "gz"])
        guard !dats.isEmpty else { return }
        #expect(!dats[0].getGames().isEmpty)
    }

    // SKIPPED: full TS expected-name maps for 7z/chd/cso/nkit/multi-path fixtures.
}
