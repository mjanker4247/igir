import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateValidatorTests")
struct CandidateValidatorTests {
    private static func datToCandidates(_ dat: any DAT) async throws -> [WriteCandidate] {
        try await dat.getGames().asyncMap { game in
            let romsWithFiles = try await game.getRoms().asyncMap { rom in
                let dummy = try await rom.toFile()
                return ROMWithFiles(rom: rom, inputFile: dummy, outputFile: dummy)
            }
            return WriteCandidate(game: game, romsWithFiles: romsWithFiles)
        }
    }

    @Test
    func doesNothingWithNoCandidates() async {
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let options = ModuleTestSupport.options { $0.commands = ["copy"] }
        let invalid = await CandidateValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: dat, candidates: [])
        #expect(invalid.isEmpty)
    }

    @Test
    func returnsNothingIfAllCandidatesHaveUniquePaths() async throws {
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "game with no ROMs")),
                Game(GameProps(name: "game with one ROM", roms: [ROM(ROMProps(name: "one", size: 1))])),
                Game(GameProps(name: "game with two ROMs", roms: [
                    ROM(ROMProps(name: "two", size: 2)),
                    ROM(ROMProps(name: "three", size: 3)),
                ])),
            ]
        ))
        let candidates = try await Self.datToCandidates(dat)
        let options = ModuleTestSupport.options { $0.commands = ["copy"] }
        let invalid = await CandidateValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: dat, candidates: candidates)
        #expect(invalid.isEmpty)
    }

    @Test
    func returnsSomethingIfSomeCandidatesHaveConflictingPaths() async throws {
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "game with no ROMs")),
                Game(GameProps(name: "game one", roms: [ROM(ROMProps(name: "one", size: 1))])),
                Game(GameProps(name: "game two", roms: [
                    ROM(ROMProps(name: "two", size: 2)),
                    ROM(ROMProps(name: "three", size: 3)),
                ])),
                Game(GameProps(name: "game three", roms: [
                    ROM(ROMProps(name: "three", size: 3)),
                    ROM(ROMProps(name: "four", size: 4)),
                ])),
                Game(GameProps(name: "game four", roms: [
                    ROM(ROMProps(name: "four", size: 4)),
                    ROM(ROMProps(name: "five", size: 5)),
                ])),
            ]
        ))
        let candidates = try await Self.datToCandidates(dat)
        let options = ModuleTestSupport.options { $0.commands = ["copy"] }
        let invalid = await CandidateValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: dat, candidates: candidates)
        let names = invalid.map { $0.getName() }.sorted()
        #expect(names == ["game four", "game three", "game two"])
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
