import Foundation
import Testing

@testable import IgirCore

@Suite("WriteCandidateTests")
struct WriteCandidateTests {
    private static func dummyFile() async throws -> File {
        try await File.fileOf(FileProps(filePath: "dummy.rom", size: 0, crc32: "00000000"))
    }

    private static func patchedFile() async throws -> File {
        let file = try await File.fileOf(FileProps(filePath: "file.rom", size: 0, crc32: "DEADBEEF"))
        let patchFile = try await File.fileOf(FileProps(filePath: "patch deadbeef.ips"))
        let patch = try IPSPatch.patchFrom(patchFile)
        return file.withPatch(patch)
    }

    @Test
    func getNameReturnsGameName() async throws {
        let game = Game(GameProps(name: "My Game"))
        let file = try await Self.dummyFile()
        let rom = ROM(ROMProps(name: "my.rom", size: 0))
        let candidate = WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)])
        #expect(candidate.getName() == "My Game")
    }

    @Test
    func isPatchedFalseWhenNoROMsHavePatches() async throws {
        let game = Game(GameProps(name: "Test Game"))
        let file = try await Self.dummyFile()
        let rom = ROM(ROMProps(name: "test.rom", size: 0))
        let candidate = WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)])
        #expect(candidate.isPatched() == false)
    }

    @Test
    func isPatchedFalseForEmptyCandidate() {
        let game = Game(GameProps(name: "Empty Game"))
        let candidate = WriteCandidate(game: game, romsWithFiles: [])
        #expect(candidate.isPatched() == false)
    }

    @Test
    func isPatchedTrueWhenAtLeastOneROMHasPatch() async throws {
        let game = Game(GameProps(name: "Patched Game"))
        let outputFile = try await Self.dummyFile()
        let inputFileWithPatch = try await Self.patchedFile()
        let rom = ROM(ROMProps(name: "file.rom", size: 0))
        let candidate = WriteCandidate(
            game: game,
            romsWithFiles: [ROMWithFiles(rom: rom, inputFile: inputFileWithPatch, outputFile: outputFile)]
        )
        #expect(candidate.isPatched() == true)
    }

    @Test
    func withGameReturnsNewInstance() async throws {
        let game = Game(GameProps(name: "Original"))
        let file = try await Self.dummyFile()
        let rom = ROM(ROMProps(name: "test.rom", size: 0))
        let candidate = WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)])
        let updated = candidate.withGame(Game(GameProps(name: "Updated")))
        #expect(updated.getName() == "Updated")
        #expect(candidate.getName() == "Original")
    }

    @Test
    func withRomsWithFilesReturnsSameInstanceWhenIdentical() async throws {
        let game = Game(GameProps(name: "Test"))
        let file = try await Self.dummyFile()
        let rom = ROM(ROMProps(name: "test.rom", size: 0))
        let romsWithFiles = [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)]
        let candidate = WriteCandidate(game: game, romsWithFiles: romsWithFiles)
        let result = candidate.withRomsWithFiles(romsWithFiles)
        #expect(result.hashCode() == candidate.hashCode())
        #expect(result.getRomsWithFiles().count == candidate.getRomsWithFiles().count)
    }

    @Test
    func withRomsWithFilesReturnsNewInstanceWhenDifferent() async throws {
        let game = Game(GameProps(name: "Test"))
        let file = try await Self.dummyFile()
        let rom1 = ROM(ROMProps(name: "one.rom", size: 1, crc32: "11111111"))
        let rom2 = ROM(ROMProps(name: "two.rom", size: 2, crc32: "22222222"))
        let original = WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom1, inputFile: file, outputFile: file)])
        let updated = original.withRomsWithFiles([ROMWithFiles(rom: rom2, inputFile: file, outputFile: file)])
        #expect(updated.hashCode() != original.hashCode())
        #expect(updated.getRomsWithFiles().count == 1)
        #expect(updated.getRomsWithFiles()[0].getRom().getName() == "two.rom")
    }

    @Test
    func hashCodeIsStable() async throws {
        let game = Game(GameProps(name: "Stable"))
        let file = try await Self.dummyFile()
        let rom = ROM(ROMProps(name: "stable.rom", size: 0))
        let candidate = WriteCandidate(game: game, romsWithFiles: [ROMWithFiles(rom: rom, inputFile: file, outputFile: file)])
        #expect(candidate.hashCode() == candidate.hashCode())
    }
}
