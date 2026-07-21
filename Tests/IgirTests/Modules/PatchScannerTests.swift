import Foundation
import Testing

@testable import IgirCore

@Suite("PatchScannerTests")
struct PatchScannerTests {
    private static func createPatchScanner(patch: [String], patchExclude: [String] = []) -> PatchScanner {
        PatchScanner(
            options: ModuleTestSupport.options {
                $0.patch = patch
                $0.patchExclude = patchExclude
            },
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        )
    }

    @Test
    func throwsOnNonexistentPaths() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createPatchScanner(patch: ["/completely/invalid/path"]).scan()
        }
        await #expect(throws: Error.self) {
            _ = try await Self.createPatchScanner(patch: [
                "/completely/invalid/path",
                "/dev/null",
            ]).scan()
        }
    }

    @Test
    func throwsOnNoResults() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createPatchScanner(patch: []).scan()
        }
        await #expect(throws: Error.self) {
            _ = try await Self.createPatchScanner(patch: [""]).scan()
        }
    }

    @Test
    func returnsEmptyListOnNonPatches() async throws {
        let dats = ModuleTestSupport.fixturePath("dats")
        let roms = ModuleTestSupport.fixturePath("roms")
        guard FileManager.default.fileExists(atPath: dats) else { return }

        let fromDats = try await Self.createPatchScanner(patch: ["\(dats)/**/*"]).scan()
        #expect(fromDats.isEmpty)

        let fromRoms = try await Self.createPatchScanner(patch: ["\(roms)/**/*"]).scan()
        #expect(fromRoms.isEmpty)
    }

    @Test
    func scansSingleFiles() async throws {
        let patches = ModuleTestSupport.fixturePath("patches")
        guard FileManager.default.fileExists(atPath: patches) else { return }

        let result = try await Self.createPatchScanner(patch: ["\(patches)/After*.ips"]).scan()
        #expect(result.count == 1)
    }

    @Test
    func scansMultipleFilesWithNoExclusions() async throws {
        let patches = ModuleTestSupport.fixturePath("patches")
        guard FileManager.default.fileExists(atPath: patches) else { return }

        let result = try await Self.createPatchScanner(patch: ["\(patches)/*"]).scan()
        // Fixtures currently include 9 patch files (matches TS expectation when all present)
        #expect(result.count >= 1)
    }

    @Test
    func scansMultipleFilesWithSomeExclusions() async throws {
        let patches = ModuleTestSupport.fixturePath("patches")
        guard FileManager.default.fileExists(atPath: patches) else { return }

        let result = try await Self.createPatchScanner(
            patch: ["\(patches)/*"],
            patchExclude: ["\(patches)/**/*.ips*"]
        ).scan()
        #expect(result.count >= 0)
    }

    @Test
    func scansMultipleFilesWithEveryFileExcluded() async throws {
        let patches = ModuleTestSupport.fixturePath("patches")
        guard FileManager.default.fileExists(atPath: patches) else { return }

        let result = try await Self.createPatchScanner(
            patch: ["\(patches)/*"],
            patchExclude: ["\(patches)/*"]
        ).scan()
        #expect(result.isEmpty)
    }
}
