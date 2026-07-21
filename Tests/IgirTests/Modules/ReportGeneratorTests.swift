import Foundation
import Testing

@testable import IgirCore

@Suite("ReportGeneratorTests")
struct ReportGeneratorTests {
    private static let datStatusEmpty = DATStatus(
        options: Options(),
        dat: LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "Empty")))),
        candidates: []
    )

    private static let gamesSingle = [
        Game(GameProps(
            name: "One",
            roms: [ROM(ROMProps(name: "One.rom", size: 123, crc32: "abcdef01"))]
        )),
    ]

    private static let gamesMultiple = [
        Game(GameProps(name: "Two", roms: [ROM(ROMProps(name: "Two.rom", size: 234, crc32: "bcdef012"))])),
        Game(GameProps(name: "Three", roms: [ROM(ROMProps(name: "Three.rom", size: 345, crc32: "cdef0123"))])),
        Game(GameProps(name: "Four", roms: [ROM(ROMProps(name: "Four.rom", size: 456, crc32: "def01234"))])),
        Game(GameProps(name: "Five", roms: [])),
    ]

    private static func buildDatStatusSingle() async throws -> DATStatus {
        let candidates = try await Self.gamesSingle.asyncMap { game in
            let romsWithFiles = try await game.getRoms().asyncMap { rom in
                let file = try await rom.toFile()
                return ROMWithFiles(rom: rom, inputFile: file, outputFile: file)
            }
            return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
        }
        return DATStatus(
            options: Options(),
            dat: LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "Single")), games: Self.gamesSingle)),
            candidates: candidates
        )
    }

    private static func buildDatStatusMultiple() async throws -> DATStatus {
        let candidates = try await Self.gamesMultiple.asyncMap { game in
            let romsWithFiles = try await game.getRoms().asyncMap { rom in
                let file = try await rom.toFile()
                return ROMWithFiles(rom: rom, inputFile: file, outputFile: file)
            }
            return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
        }
        return DATStatus(
            options: Options(),
            dat: LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "Multiple")), games: Self.gamesMultiple)),
            candidates: candidates
        )
    }

    private static func wrapReportGenerator(
        romFiles: [File],
        cleanedOutputFiles: [String],
        datStatuses: [DATStatus],
        callback: (String) throws -> Void
    ) async throws {
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FsUtil.rmSync(tempDir, force: true) }
        let reportOutput = (tempDir as NSString).appendingPathComponent("report.csv")

        var props = OptionsProps()
        props.reportOutput = reportOutput
        let options = Options(props)

        try await ReportGenerator(options: options, progressBar: ModuleTestSupport.progressBar())
            .generate(
                scannedRomFiles: romFiles,
                cleanedOutputFiles: cleanedOutputFiles,
                datStatuses: datStatuses
            )

        let contents = String(data: try FsUtil.readFile(reportOutput), encoding: .utf8) ?? ""
        try callback(contents)
    }

    @Test
    func returnsEmptyContentsForEmptyDat() async throws {
        try await Self.wrapReportGenerator(romFiles: [], cleanedOutputFiles: [], datStatuses: [Self.datStatusEmpty]) { contents in
            #expect(contents == "")
        }
    }

    @Test
    func returnsOneRowForEveryGameInSingleGameDat() async throws {
        try await Self.wrapReportGenerator(
            romFiles: [],
            cleanedOutputFiles: [],
            datStatuses: [try await Self.buildDatStatusSingle()]
        ) { contents in
            #expect(contents.contains("Single,One,FOUND"))
            #expect(contents.contains("DAT Name,Game Name,Status"))
        }
    }

    @Test
    func returnsOneRowForEveryGameInMultipleGameDat() async throws {
        try await Self.wrapReportGenerator(
            romFiles: [],
            cleanedOutputFiles: [],
            datStatuses: [try await Self.buildDatStatusMultiple()]
        ) { contents in
            #expect(contents.contains("Multiple,Five,FOUND"))
            #expect(contents.contains("Multiple,Four,FOUND"))
            #expect(contents.contains("Multiple,Three,FOUND"))
            #expect(contents.contains("Multiple,Two,FOUND"))
        }
    }

    @Test
    func returnsRowsForDuplicateAndUnusedFiles() async throws {
        try await Self.wrapReportGenerator(
            romFiles: [
                try await File.fileOf(FileProps(filePath: "One.rom", size: 123, crc32: "abcdef01")),
                try await File.fileOf(FileProps(filePath: "One (Duplicate).rom", size: 123, crc32: "abcdef01")),
                try await File.fileOf(FileProps(filePath: "Two (Duplicate).rom", size: 234, crc32: "bcdef012")),
                try await File.fileOf(FileProps(filePath: "Two.rom", size: 234, crc32: "bcdef012")),
                try await File.fileOf(FileProps(filePath: "Three.rom", size: 345, crc32: "cdef0123")),
                try await File.fileOf(FileProps(filePath: "Four.rom", size: 456, crc32: "def01234")),
                try await File.fileOf(FileProps(filePath: "Four (Duplicate).rom", size: 456, crc32: "def01234")),
                try await File.fileOf(FileProps(filePath: "Five.rom", size: 567, crc32: "ef012345")),
            ],
            cleanedOutputFiles: [],
            datStatuses: [try await Self.buildDatStatusMultiple()]
        ) { contents in
            #expect(contents.contains(",DUPLICATE,"))
            #expect(contents.contains(",UNUSED,"))
        }
    }

    @Test
    func returnsRowsForCleanedFiles() async throws {
        try await Self.wrapReportGenerator(
            romFiles: [
                try await File.fileOf(FileProps(filePath: "One.rom", size: 123, crc32: "abcdef01")),
                try await File.fileOf(FileProps(filePath: "Two.rom", size: 234, crc32: "bcdef012")),
            ],
            cleanedOutputFiles: ["Three.rom", "Four.rom"],
            datStatuses: [try await Self.buildDatStatusMultiple()]
        ) { contents in
            #expect(contents.contains(",DELETED,Three.rom"))
            #expect(contents.contains(",DELETED,Four.rom"))
            #expect(contents.contains(",UNUSED,"))
        }
    }

    @Test
    func returnsOneRowForEveryGameInMultipleDats() async throws {
        try await Self.wrapReportGenerator(
            romFiles: [],
            cleanedOutputFiles: [],
            datStatuses: [
                Self.datStatusEmpty,
                try await Self.buildDatStatusSingle(),
                try await Self.buildDatStatusMultiple(),
            ]
        ) { contents in
            #expect(contents.contains("Multiple,Five,FOUND"))
            #expect(contents.contains("Single,One,FOUND"))
        }
    }
}

private extension Array {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        result.reserveCapacity(count)
        for element in self {
            result.append(try await transform(element))
        }
        return result
    }
}
