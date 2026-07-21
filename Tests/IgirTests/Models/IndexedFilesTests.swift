import Foundation
import Testing

@testable import IgirCore

@Suite("IndexedFilesTests")
struct IndexedFilesTests {
    private static func makeFiles() async throws -> [File] {
        [
            try await File.fileOf(FileProps(filePath: "one", size: 1, crc32: "11111111")),
            try await File.fileOf(FileProps(
                filePath: "two",
                size: 2,
                crc32: "22222222",
                md5: "22222222222222222222222222222222",
                fileHeader: ROMHeader.headerFromFilename("two.lnx")
            )),
            try await File.fileOf(FileProps(
                filePath: "three",
                size: 3,
                md5: "33333333333333333333333333333333"
            )),
            try await File.fileOf(FileProps(
                filePath: "four",
                size: 4,
                md5: "44444444444444444444444444444444",
                sha1: "4444444444444444444444444444444444444444"
            )),
            try await File.fileOf(FileProps(
                filePath: "five",
                size: 5,
                sha1: "5555555555555555555555555555555555555555"
            )),
            try await File.fileOf(FileProps(
                filePath: "six",
                size: 6,
                sha1: "6666666666666666666666666666666666666666",
                sha256: "6666666666666666666666666666666666666666666666666666666666666666",
                fileHeader: ROMHeader.headerFromFilename("six.nes")
            )),
            try await File.fileOf(FileProps(
                filePath: "seven",
                size: 7,
                sha256: "7777777777777777777777777777777777777777777777777777777777777777"
            )),
        ]
    }

    @Test
    func findsFilesBasedOnCRC32() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(name: "", size: 1, crc32: "11111111"))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(name: "", size: 2, crc32: "22222222"))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(name: "", size: 999_999, crc32: "22222222"))).count == 0)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(name: "", size: 0, crc32: "FFFFFFFF"))).count == 0)
    }

    @Test
    func findsFilesBasedOnMD5() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, md5: "33333333333333333333333333333333"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, md5: "44444444444444444444444444444444"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, md5: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"
        ))).count == 0)
    }

    @Test
    func findsFilesBasedOnSHA1() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, sha1: "4444444444444444444444444444444444444444"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, sha1: "5555555555555555555555555555555555555555"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "", size: 0, sha1: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"
        ))).count == 0)
    }

    @Test
    func deduplicatesFileMatchedByMultipleChecksums() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            md5: "44444444444444444444444444444444",
            sha1: "4444444444444444444444444444444444444444"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            sha1: "6666666666666666666666666666666666666666",
            sha256: "6666666666666666666666666666666666666666666666666666666666666666"
        ))).count == 1)
    }

    @Test
    func returnsAllFilesWhenChecksumsMatchDifferentFiles() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            sha256: "7777777777777777777777777777777777777777777777777777777777777777",
            sha1: "5555555555555555555555555555555555555555"
        ))).count == 2)
    }

    @Test
    func findsFilesBasedOnSHA256() async throws {
        let indexedFiles = IndexedFiles.fromFiles(try await Self.makeFiles())
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            sha256: "6666666666666666666666666666666666666666666666666666666666666666"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            sha256: "7777777777777777777777777777777777777777777777777777777777777777"
        ))).count == 1)
        #expect(indexedFiles.findFiles(rom: ROM(ROMProps(
            name: "",
            size: 0,
            sha256: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"
        ))).count == 0)
    }
}
