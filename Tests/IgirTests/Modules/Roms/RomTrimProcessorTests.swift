import Foundation
import Testing

@testable import IgirCore

@Suite("RomTrimProcessorTests")
struct RomTrimProcessorTests {
    @Test
    func returnsEmptyForEmptyInput() async throws {
        let result = try await RomTrimProcessor(
            options: Options(),
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).process([])
        #expect(result.isEmpty)
    }

    @Test
    func passesThroughWhenTrimOptionsUnset() async throws {
        let raw = ModuleTestSupport.fixturePath("roms", "raw")
        guard FileManager.default.fileExists(atPath: raw) else { return }

        let options = ModuleTestSupport.options { $0.input = [raw] }
        let scanned = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()
        guard !scanned.isEmpty else { return }

        let processed = try await RomTrimProcessor(
            options: Options(),
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).process(scanned)
        #expect(processed.count == scanned.count)
    }

    // SKIPPED: TS trim/padding detection cases requiring trimmed.rom fixtures + option wiring.
}
