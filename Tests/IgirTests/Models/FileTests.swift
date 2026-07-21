import Foundation
import Testing

@testable import IgirCore

@Suite("FileTests")
struct FileTests {
    private static func fixturePath(_ components: String...) -> String {
        var url = Bundle.module.resourceURL!.appendingPathComponent("Fixtures")
        for component in components {
            url = url.appendingPathComponent(component)
        }
        return url.path
    }

    @Test
    func fileOfDoesNotThrowWhenFileDoesNotExist() async throws {
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("file"))
        let file = try await File.fileOf(FileProps(filePath: tempFile))
        #expect(file.getFilePath() == (tempFile as NSString).standardizingPath)
        #expect(file.getSize() == 0)
        #expect(file.getSizeWithoutHeader() == 0)
        #expect(file.getExtractedFilePath() == (tempFile as NSString).lastPathComponent)
        #expect(file.getCrc32() == nil)
        #expect(file.getCrc32WithoutHeader() == nil)
        #expect(file.getMd5() == nil)
        #expect(file.getSha1() == nil)
        #expect(file.getSha256() == nil)
    }

    @Test
    func getFilePathReturnsStandardizedPath() async throws {
        let file = try await File.fileOf(FileProps(filePath: ("some" as NSString).appendingPathComponent("path")))
        #expect(file.getFilePath() == (("some" as NSString).appendingPathComponent("path") as NSString).standardizingPath)
    }

    @Test(arguments: [0, 1, 100, 10_000] as [Int])
    func getSizeFromTouchedFile(size: Int) async throws {
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        let tempFile = try await FsUtil.mktemp(prefix: (tempDir as NSString).appendingPathComponent("file"))
        let io = try await IOFile.fileOfSize(tempFile, flags: "r", size: size)
        try await io.close()

        let file = try await File.fileOf(FileProps(filePath: tempFile))
        #expect(file.getSize() == size)
        try? await FsUtil.rm(tempDir, force: true, recursive: true)
    }

    @Test(arguments: [
        ("0", "00000000"),
        ("1", "00000001"),
        ("001", "00000001"),
        ("2002", "00002002"),
        ("00000000", "00000000"),
    ] as [(String, String)])
    func getCrc32FromConstructorValue(crc: String, expectedCrc: String) async throws {
        let file = try await File.fileOf(FileProps(
            filePath: ("some" as NSString).appendingPathComponent("path"),
            size: 0,
            crc32: crc
        ))
        #expect(file.getCrc32() == expectedCrc)
        #expect(file.getCrc32WithoutHeader() == expectedCrc)
        #expect(file.getMd5() == nil)
        #expect(file.getSha1() == nil)
        #expect(file.getSha256() == nil)
    }

    @Test(arguments: [
        ("empty.rom", "00000000"),
        ("fizzbuzz.nes", "370517b5"),
        ("foobar.lnx", "b22c9747"),
        ("loremipsum.rom", "70856527"),
    ] as [(String, String)])
    func getCrc32HashesFullFile(fileName: String, expectedCrc: String) async throws {
        let filePath = Self.fixturePath("roms", "raw", fileName)
        let file = try await File.fileOf(FileProps(filePath: filePath), checksumBitmask: .crc32)
        #expect(file.getCrc32() == expectedCrc)
        #expect(file.getCrc32WithoutHeader() == expectedCrc)
        #expect(file.getMd5() == nil)
        #expect(file.getSha1() == nil)
        #expect(file.getSha256() == nil)
    }

    // Skipped from TS file.test.ts (for now): hardlink/symlink size resolution,
    // header/padding/patch transforms, extract streams — port once those File APIs
    // are exercised elsewhere and fixture coverage is confirmed.
}
