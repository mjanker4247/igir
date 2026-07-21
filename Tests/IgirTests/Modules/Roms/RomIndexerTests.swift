import Foundation
import Testing

@testable import IgirCore

@Suite("RomIndexerTests")
struct RomIndexerTests {
    private static let crc = "12345678"
    private static let size = 1

    private static func indexAndFind(_ files: [File], mutate: (inout OptionsProps) -> Void = { _ in }) -> [File] {
        let options = ModuleTestSupport.options(mutate)
        return RomIndexer(options: options, progressBar: ModuleTestSupport.progressBar())
            .index(files)
            .findFiles(files[0])
    }

    @Test
    func prefersNonOutputFilesOverOutputFiles() async throws {
        let plain = try await File.fileOf(FileProps(filePath: "input/rom.rom", size: Self.size, crc32: Self.crc))
        let outputFile = try await File.fileOf(FileProps(
            filePath: "output/rom.rom",
            size: Self.size,
            crc32: Self.crc,
            canBeCandidateInput: false
        ))
        let sorted = Self.indexAndFind([outputFile, plain])
        #expect(sorted[0].getFilePath() == plain.getFilePath())
        #expect(sorted[1].getFilePath() == outputFile.getFilePath())
    }

    @Test
    func doesNotAffectOrderingWhenAllNonOutput() async throws {
        let a = try await File.fileOf(FileProps(filePath: "a.rom", size: Self.size, crc32: Self.crc))
        let b = try await File.fileOf(FileProps(filePath: "b.rom", size: Self.size, crc32: Self.crc))
        let sorted = Self.indexAndFind([b, a])
        #expect(sorted[0].getFilePath() == a.getFilePath())
        #expect(sorted[1].getFilePath() == b.getFilePath())
    }

    @Test
    func indexesEmptyList() {
        let indexed = RomIndexer(options: Options(), progressBar: ModuleTestSupport.progressBar()).index([])
        #expect(indexed.getSize() == 0)
    }

    // SKIPPED: archive-type preference ordering (zip/7z/rar/tar/chd/rvz/cso) from TS.
}
