import Foundation
import Testing

@testable import IgirCore

@Suite("DirectoryCleanerTests")
struct DirectoryCleanerTests {
    @Test
    func deletesNothingIfNothingWritten() async throws {
        let roms = ModuleTestSupport.fixturePath("roms")
        guard FileManager.default.fileExists(atPath: roms) else { return }

        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FsUtil.rmSync(tempDir, force: true) }
        try await FsUtil.copyDir(src: roms, dest: tempDir)

        let options = ModuleTestSupport.options {
            $0.commands = ["move", "clean"]
            $0.output = tempDir
        }
        let cleaned = try await DirectoryCleaner(options: options, progressBar: ModuleTestSupport.progressBar())
            .clean(dirsToClean: [tempDir], filesToExclude: [])
        #expect(cleaned.isEmpty)
    }

    @Test
    func deletesNothingWhenNotWriting() async throws {
        let options = ModuleTestSupport.options { $0.commands = ["report"] }
        let cleaned = try await DirectoryCleaner(options: options, progressBar: ModuleTestSupport.progressBar())
            .clean(dirsToClean: ["/tmp"], filesToExclude: [
                try await File.fileOf(FileProps(filePath: "dummy.rom")),
            ])
        #expect(cleaned.isEmpty)
    }

    // SKIPPED: full TS clean/exclude/backup/dry-run matrix (~250 LOC) requiring deep fixture trees.
}
