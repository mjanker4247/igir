import Foundation
import IgirTorrentZip
import IgirZip
import IgirZlib
import IgirZstd
import XCTest

final class TorrentZipComplianceTests: XCTestCase {
    func testTorrentZipRoundTripValidates() async throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("tz-\(UUID().uuidString).zip").path
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        try TZWriter.write(
            to: tmp,
            format: .torrentZip,
            entries: [
                ("b.txt", Data("world!".utf8)),
                ("a.txt", Data("hello".utf8)),
                ("sub\\c.bin", Data([1, 2, 3])),
            ]
        )

        let reader = ZipReader(zipFilePath: tmp)
        let headers = try reader.centralDirectoryFileHeaders()
        XCTAssertEqual(headers.map { $0.fileNameResolved() }, ["a.txt", "b.txt", "sub/c.bin"])

        for header in headers {
            XCTAssertEqual(header.fileNameLength, UInt16(header.fileNameResolved().utf8.count))
            XCTAssertEqual(header.compressionMethod, .deflate)
            XCTAssertEqual(header.fileModificationTime, 48_128)
            XCTAssertEqual(header.fileModificationDate, 8_600)
            XCTAssertEqual(header.generalPurposeBitFlag, 0x0002)
        }

        let eocd = try reader.endOfCentralDirectoryRecord()
        var cdCRC: UInt32 = 0
        for header in headers {
            cdCRC = Zlib.crc32(header.raw, seed: cdCRC)
        }
        XCTAssertEqual(eocd.comment, "TORRENTZIPPED-\(String(format: "%08X", cdCRC))")
        XCTAssertEqual(eocd.comment.count, 22)

        let result = try await TZValidator.validate(reader)
        XCTAssertEqual(result, .validTorrentZip)
    }

    func testRvZstdZeroByteUsesStoreAndValidates() async throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("rvzstd-\(UUID().uuidString).zip").path
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        try TZWriter.write(
            to: tmp,
            format: .rvzstd,
            entries: [
                ("empty.bin", Data()),
                ("x.bin", Data("x".utf8)),
            ]
        )

        let reader = ZipReader(zipFilePath: tmp)
        let headers = try reader.centralDirectoryFileHeaders()
        let byName = Dictionary(uniqueKeysWithValues: headers.map { ($0.fileNameResolved(), $0) })

        XCTAssertEqual(byName["empty.bin"]?.compressionMethod, .store)
        XCTAssertEqual(byName["empty.bin"]?.versionNeeded, 20)
        XCTAssertEqual(byName["x.bin"]?.compressionMethod, .zstd)
        XCTAssertEqual(byName["x.bin"]?.versionNeeded, 63)

        let eocd = try reader.endOfCentralDirectoryRecord()
        XCTAssertTrue(eocd.comment.hasPrefix("RVZSTD-"))
        XCTAssertEqual(eocd.comment.count, 15)

        let result = try await TZValidator.validate(reader)
        XCTAssertEqual(result, .validRvZstd)
    }

    func testUtf8FlagWhenNotCp437() async throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("tz-utf8-\(UUID().uuidString).zip").path
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        try TZWriter.write(
            to: tmp,
            format: .torrentZip,
            entries: [("日本語.rom", Data([0]))]
        )

        let reader = ZipReader(zipFilePath: tmp)
        let header = try reader.centralDirectoryFileHeaders()[0]
        XCTAssertEqual(header.generalPurposeBitFlag, 0x0802)
        let result = try await TZValidator.validate(reader)
        XCTAssertEqual(result, .validTorrentZip)
    }

    func testUnsortedAddStreamThrows() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("tz-unsorted-\(UUID().uuidString).zip").path
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        let writer = try TZWriter.open(filePath: tmp, format: .torrentZip)
        try writer.addStream(data: Data([1]), filename: "z.bin", uncompressedSize: 1)
        XCTAssertThrowsError(
            try writer.addStream(data: Data([2]), filename: "a.bin", uncompressedSize: 1)
        ) { error in
            guard case TZWriterError.entriesNotSorted = error else {
                return XCTFail("expected entriesNotSorted, got \(error)")
            }
        }
        try? writer.close()
    }

    func testOmitsImpliedDirectories() {
        let names = TorrentZipPath.sortedTorrentZipOrder([
            "a/a1.rom",
            "a/",
            "b/",
            "set1\\file.bin",
        ])
        XCTAssertEqual(names, ["a/a1.rom", "b/", "set1/file.bin"])
    }

    func testVersionsReported() {
        XCTAssertFalse(Zlib.version().isEmpty)
        XCTAssertFalse(Zstd.version().isEmpty)
    }
}
