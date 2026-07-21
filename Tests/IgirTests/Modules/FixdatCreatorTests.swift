import Foundation
import Testing

@testable import IgirCore

@Suite("FixdatCreatorTests")
struct FixdatCreatorTests {
    private static let gameWithNoRoms = Game(GameProps(name: "game with no ROMs"))
    private static let gameWithOneRom = Game(GameProps(
        name: "game with one ROM",
        release: [
            Release(name: "game with one ROM", region: "USA"),
            Release(name: "game with one ROM", region: "EUR"),
        ],
        roms: [ROM(ROMProps(name: "one.rom", size: 1, crc32: "12345678"))]
    ))
    private static let gameWithTwoRoms = Game(GameProps(
        name: "game with two ROMs",
        roms: [
            ROM(ROMProps(name: "two.a", size: 2, crc32: "abcdef90")),
            ROM(ROMProps(name: "two.b", size: 3, crc32: "09876543")),
        ]
    ))
    private static let dat = LogiqxDAT(LogiqxDATProps(
        header: Header(),
        games: [gameWithNoRoms, gameWithOneRom, gameWithTwoRoms]
    ))

    private static func generateCandidates(_ games: [Game]) async throws -> [WriteCandidate] {
        try await games.asyncMap { game in
            let romsWithFiles = try await game.getRoms().asyncMap { rom in
                let file = try await rom.toFile()
                return ROMWithFiles(rom: rom, inputFile: file, outputFile: file)
            }
            return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
        }
    }

    private static func runFixdatCreator(
        commands: [String],
        candidates: [WriteCandidate]
    ) async throws -> String? {
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { try? FsUtil.rmSync(tempDir, force: true) }

        var props = OptionsProps()
        props.commands = commands
        props.fixdatOutput = tempDir
        let options = Options(props)

        let path = try await FixdatCreator(options: options, progressBar: ModuleTestSupport.progressBar())
            .create(originalDat: Self.dat, candidates: candidates)
        if let path {
            #expect(await FsUtil.exists(path))
            let data = try FsUtil.readFile(path)
            return String(data: data, encoding: .utf8)
        }
        return nil
    }

    @Test
    func doesNothingIfOptionIsFalse() async throws {
        let candidates = try await Self.generateCandidates([])
        let contents = try await Self.runFixdatCreator(commands: [], candidates: candidates)
        #expect(contents == nil)
    }

    @Test
    func doesNothingIfNoRomsAreMissing() async throws {
        let candidates = try await Self.generateCandidates([Self.gameWithOneRom, Self.gameWithTwoRoms])
        let contents = try await Self.runFixdatCreator(commands: ["fixdat"], candidates: candidates)
        #expect(contents == nil)
    }

    @Test
    func writesSomeRomsIfSomeRomsAreMissing() async throws {
        let candidates = try await Self.generateCandidates([Self.gameWithTwoRoms])
        let contents = try await Self.runFixdatCreator(commands: ["fixdat"], candidates: candidates)
        #expect(contents != nil)
        #expect(contents!.contains(Self.gameWithOneRom.getName()))
        #expect(!contents!.contains(Self.gameWithTwoRoms.getName()))
    }

    @Test
    func writesAllRomsIfAllRomsAreMissing() async throws {
        let candidates = try await Self.generateCandidates([])
        let contents = try await Self.runFixdatCreator(commands: ["fixdat"], candidates: candidates)
        #expect(contents != nil)
        #expect(contents!.contains(Self.gameWithOneRom.getName()))
        #expect(contents!.contains(Self.gameWithTwoRoms.getName()))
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
