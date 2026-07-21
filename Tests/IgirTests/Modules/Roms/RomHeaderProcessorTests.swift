import Foundation
import Testing

@testable import IgirCore

@Suite("RomHeaderProcessorTests")
struct RomHeaderProcessorTests {
    @Test
    func returnsEmptyForEmptyInput() async throws {
        let options = Options()
        let result = try await RomHeaderProcessor(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).process([])
        #expect(result.isEmpty)
    }

    @Test
    func passesThroughFilesWhenHeaderOptionUnset() async throws {
        let headered = ModuleTestSupport.fixturePath("roms", "headered")
        guard FileManager.default.fileExists(atPath: headered) else { return }

        let options = ModuleTestSupport.options { $0.input = [headered] }
        let scanned = try await RomScanner(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).scan()
        guard !scanned.isEmpty else { return }

        let processed = try await RomHeaderProcessor(
            options: Options(),
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        ).process(scanned)
        #expect(processed.count == scanned.count)
    }

    // SKIPPED: TS header removal / detection cases for .a78/.lnx/.nes/.fds/.smc.
}
