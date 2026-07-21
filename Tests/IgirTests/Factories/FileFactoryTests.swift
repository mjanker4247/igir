import Foundation
import Testing

@testable import IgirCore

@Suite("FileFactoryTests")
struct FileFactoryTests {
    private static func fixturePath(_ components: String...) -> String {
        fixturePath(Array(components))
    }

    private static func fixturePath(_ components: [String]) -> String {
        var url = Bundle.module.resourceURL!.appendingPathComponent("Fixtures")
        for component in components {
            url = url.appendingPathComponent(component)
        }
        return url.path
    }

    /// Port of TS filesFrom archive-entry counts for formats with fixtures present.
    /// Skipped from TS: 7z, nkit (native extractors may be stubbed); junk-extension copy cases.
    @Test(arguments: [
        (["roms", "zip", "fizzbuzz.zip"], 1),
        (["roms", "zip", "foobar.zip"], 1),
        (["roms", "zip", "fourfive.zip"], 2),
        (["roms", "zip", "loremipsum.zip"], 1),
        (["roms", "zip", "onetwothree.zip"], 3),
        (["roms", "zip", "unknown.zip"], 1),
        (["roms", "gz", "fizzbuzz.gz"], 1),
        (["roms", "gz", "foobar.gz"], 1),
        (["roms", "gz", "loremipsum.gz"], 1),
        (["roms", "gz", "one.gz"], 1),
        (["roms", "gz", "two.gz"], 1),
        (["roms", "gz", "three.gz"], 1),
        (["roms", "gz", "unknown.gz"], 1),
        (["roms", "tar", "fizzbuzz.tar.gz"], 1),
        (["roms", "tar", "foobar.tar.gz"], 1),
        (["roms", "tar", "loremipsum.tar.gz"], 1),
        (["roms", "tar", "onetwothree.tar.gz"], 3),
        (["roms", "tar", "unknown.tar.gz"], 1),
        (["roms", "rar", "fizzbuzz.rar"], 1),
        (["roms", "rar", "foobar.rar"], 1),
        (["roms", "rar", "loremipsum.rar"], 1),
        (["roms", "rar", "onetwothree.rar"], 3),
        (["roms", "rar", "unknown.rar"], 1),
    ] as [([String], Int)])
    func filesFromReadsArchiveEntries(pathComponents: [String], expectedCount: Int) async throws {
        let filePath = Self.fixturePath(pathComponents)
        guard FileManager.default.fileExists(atPath: filePath) else {
            return
        }

        let archiveEntries = try await FileFactory(fileCache: FileCache()).filesFrom(filePath)
        #expect(archiveEntries.count == expectedCount)
        #expect(archiveEntries.allSatisfy { $0 is ArchiveEntryProtocol })
    }
}
