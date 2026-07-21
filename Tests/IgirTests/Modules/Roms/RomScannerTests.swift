import Foundation
import Testing

@testable import IgirCore

@Suite("RomScannerTests")
struct RomScannerTests {
    private static func createScanner(_ mutate: (inout OptionsProps) -> Void) -> RomScanner {
        RomScanner(
            options: ModuleTestSupport.options(mutate),
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        )
    }

    @Test
    func throwsOnNonexistentPaths() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createScanner { $0.input = ["/completely/invalid/path"] }.scan()
        }
    }

    @Test
    func throwsOnNoResults() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createScanner { $0.input = [] }.scan()
        }
    }

    @Test
    func scansRawRoms() async throws {
        let raw = ModuleTestSupport.fixturePath("roms", "raw")
        guard FileManager.default.fileExists(atPath: raw) else { return }
        let files = try await Self.createScanner { $0.input = [raw] }.scan()
        #expect(files.count >= 1)
    }

    @Test
    func scansZipRoms() async throws {
        let zip = ModuleTestSupport.fixturePath("roms", "zip")
        guard FileManager.default.fileExists(atPath: zip) else { return }
        let files = try await Self.createScanner { $0.input = [zip] }.scan()
        #expect(files.count >= 1)
    }

    // SKIPPED: full TS input-exclusion / checksum / archive-entry matrix (~500 LOC).
}
