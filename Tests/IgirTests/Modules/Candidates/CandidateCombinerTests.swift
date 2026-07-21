import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateCombinerTests")
struct CandidateCombinerTests {
    @Test
    func doesNothingIfOptionNotSpecified() async throws {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(HeaderProps(name: "dat")),
            games: [Game(GameProps(name: "a")), Game(GameProps(name: "b"))]
        ))
        let dummy = try await File.fileOf(FileProps(filePath: "x.rom", size: 0, crc32: "00000000"))
        let candidates = [
            WriteCandidate(game: dat.getGames()[0], romsWithFiles: [
                ROMWithFiles(rom: ROM(ROMProps(name: "a.rom", size: 0)), inputFile: dummy, outputFile: dummy),
            ]),
            WriteCandidate(game: dat.getGames()[1], romsWithFiles: [
                ROMWithFiles(rom: ROM(ROMProps(name: "b.rom", size: 0)), inputFile: dummy, outputFile: dummy),
            ]),
        ]
        let result = await CandidateCombiner(options: options, progressBar: ModuleTestSupport.progressBar())
            .combine(dat: dat, candidates: candidates)
        #expect(result.count == candidates.count)
    }

    @Test
    func doesNothingWithNoFiles() async {
        let options = ModuleTestSupport.options { $0.zipDatName = true }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "dat"))))
        let result = await CandidateCombiner(options: options, progressBar: ModuleTestSupport.progressBar())
            .combine(dat: dat, candidates: [])
        #expect(result.isEmpty)
    }

    @Test
    func combinesCandidatesWhenZipDatName() async throws {
        let options = ModuleTestSupport.options { $0.zipDatName = true }
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(HeaderProps(name: "combined")),
            games: [
                Game(GameProps(name: "one")),
                Game(GameProps(name: "two")),
            ]
        ))
        let dummy = try await File.fileOf(FileProps(filePath: "x.rom", size: 0, crc32: "00000000"))
        let candidates = dat.getGames().enumerated().map { idx, game in
            WriteCandidate(game: game, romsWithFiles: [
                ROMWithFiles(
                    rom: ROM(ROMProps(name: "rom\(idx).rom", size: 0)),
                    inputFile: dummy,
                    outputFile: dummy
                ),
            ])
        }
        let result = await CandidateCombiner(options: options, progressBar: ModuleTestSupport.progressBar())
            .combine(dat: dat, candidates: candidates)
        #expect(result.count == 1)
        #expect(result[0].getRomsWithFiles().count == candidates.count)
    }
}
