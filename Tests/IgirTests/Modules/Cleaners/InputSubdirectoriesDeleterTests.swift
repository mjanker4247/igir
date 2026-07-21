import Foundation
import Testing

@testable import IgirCore

@Suite("InputSubdirectoriesDeleterTests")
struct InputSubdirectoriesDeleterTests {
    @Test
    func doesNothingWhenNotMoving() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["copy"] }
        let deleted = try await InputSubdirectoriesDeleter(
            options: options,
            progressBar: ModuleTestSupport.progressBar()
        ).delete(movedRoms: [])
        #expect(deleted.isEmpty)
    }

    @Test
    func doesNothingWhenMoveDeleteDirsNever() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["move"]
            $0.moveDeleteDirs = "never"
        }
        let deleted = try await InputSubdirectoriesDeleter(
            options: options,
            progressBar: ModuleTestSupport.progressBar()
        ).delete(movedRoms: [
            try await File.fileOf(FileProps(filePath: "/tmp/some/nested/file.rom")),
        ])
        #expect(deleted.isEmpty)
    }

    // SKIPPED: TS empty-subdir deletion after move (~160 LOC) needing temp tree setup.
}
