import Foundation
import Testing

@testable import IgirCore

@Suite("Zip archive read/extract")
struct ZipArchiveTests {
    private static var zipFixtures: URL {
        Bundle.module.resourceURL!
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("roms")
            .appendingPathComponent("zip")
    }

    private static func zipPath(_ name: String) -> String {
        zipFixtures.appendingPathComponent(name).path
    }

    @Test
    func listsFizzbuzzEntry() async throws {
        let zip = Zip(Self.zipPath("fizzbuzz.zip"))
        let entries = try await zip.getArchiveEntries(checksumBitmask: .crc32, callback: nil, shouldForceChecksumCalculation: false)
        #expect(entries.count == 1)
        #expect(entries[0].getEntryPath() == "fizzbuzz.nes")
        #expect(entries[0].getCrc32() == "370517b5")
        let file = try #require(entries[0] as? ArchiveEntry<Zip>)
        #expect(file.getSize() == 9)
    }

    @Test
    func listsNestedEntriesAndSkipsDirectories() async throws {
        let zip = Zip(Self.zipPath("onetwothree.zip"))
        let entries = try await zip.getArchiveEntries(checksumBitmask: .crc32, callback: nil, shouldForceChecksumCalculation: false)
        #expect(entries.count == 3)
        let paths = Set(entries.map { $0.getEntryPath() })
        #expect(paths == Set(["1/one.rom", "2/two.rom", "3/three.rom"]))
    }

    @Test
    func listsEmptyZip() async throws {
        let zip = Zip(Self.zipPath("empty.zip"))
        let entries = try await zip.getArchiveEntries(checksumBitmask: .crc32, callback: nil, shouldForceChecksumCalculation: false)
        #expect(entries.isEmpty)
    }

    @Test
    func headerCrcWithoutHashingWhenBitmaskIsCrc32() async throws {
        let zip = Zip(Self.zipPath("foobar.zip"))
        let entries = try await zip.getArchiveEntries(checksumBitmask: .crc32, callback: nil, shouldForceChecksumCalculation: false)
        let file = try #require(entries[0] as? ArchiveEntry<Zip>)
        #expect(file.getCrc32() == "b22c9747")
        #expect(file.getMd5() == nil)
        #expect(file.getSize() == 7)
    }

    @Test
    func computesMd5WhenRequested() async throws {
        let zip = Zip(Self.zipPath("foobar.zip"))
        let entries = try await zip.getArchiveEntries(checksumBitmask: [.crc32, .md5], callback: nil, shouldForceChecksumCalculation: false)
        let file = try #require(entries[0] as? ArchiveEntry<Zip>)
        #expect(file.getCrc32() == "b22c9747")
        #expect(file.getMd5() == "14758f1afd44c09b7992073ccf00b43d")
    }

    @Test
    func extractsEntryToFile() async throws {
        let zip = Zip(Self.zipPath("fizzbuzz.zip"))
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FileManager.default.removeItem(atPath: tempDir) }
        let outPath = (tempDir as NSString).appendingPathComponent("fizzbuzz.nes")

        try await zip.extractEntryToFile(entryPath: "fizzbuzz.nes", extractedFilePath: outPath, callback: nil)

        let data = try Data(contentsOf: URL(fileURLWithPath: outPath))
        #expect(data.count == 9)
        let checksums = try await FileChecksums.hashData(data, checksumBitmask: .crc32)
        #expect(checksums.crc32 == "370517b5")
    }

    @Test
    func extractsNestedEntryWithBackslashPath() async throws {
        let zip = Zip(Self.zipPath("onetwothree.zip"))
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FileManager.default.removeItem(atPath: tempDir) }
        let outPath = (tempDir as NSString).appendingPathComponent("one.rom")

        try await zip.extractEntryToFile(entryPath: "1\\one.rom", extractedFilePath: outPath, callback: nil)

        let data = try Data(contentsOf: URL(fileURLWithPath: outPath))
        #expect(data.count == 4)
        let checksums = try await FileChecksums.hashData(data, checksumBitmask: .crc32)
        #expect(checksums.crc32 == "f817a89f")
    }

    @Test
    func extractMissingEntryThrows() async throws {
        let zip = Zip(Self.zipPath("fizzbuzz.zip"))
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FileManager.default.removeItem(atPath: tempDir) }
        let outPath = (tempDir as NSString).appendingPathComponent("missing.rom")

        await #expect(throws: IgirException.self) {
            try await zip.extractEntryToFile(entryPath: "nope.rom", extractedFilePath: outPath, callback: nil)
        }
    }

    @Test
    func invalidZipThrowsOnList() async throws {
        let zip = Zip(Self.zipPath("invalid.zip"))
        await #expect(throws: Error.self) {
            _ = try await zip.getArchiveEntries(checksumBitmask: .crc32, callback: nil, shouldForceChecksumCalculation: false)
        }
    }
}
