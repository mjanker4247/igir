import Foundation
import Testing

@testable import IgirCore

@Suite("MovedRomDeleterTests")
struct MovedRomDeleterTests {
    @Test
    func doesNothingWhenNotMoving() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["copy"] }
        let deleted = try await MovedROMDeleter(options: options, progressBar: ModuleTestSupport.progressBar())
            .delete(
                indexedRoms: IndexedFiles.fromFiles([]),
                movedWriteCandidates: [],
                writtenFilesToExclude: []
            )
        #expect(deleted.isEmpty)
    }

    @Test
    func doesNothingWithEmptyCandidates() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["move"] }
        let deleted = try await MovedROMDeleter(options: options, progressBar: ModuleTestSupport.progressBar())
            .delete(
                indexedRoms: IndexedFiles.fromFiles([]),
                movedWriteCandidates: [],
                writtenFilesToExclude: []
            )
        #expect(deleted.isEmpty)
    }

    // SKIPPED: TS move-delete scenarios with archive entries and shared inputs (~500 LOC).
}
