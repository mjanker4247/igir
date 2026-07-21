import Foundation
import Testing

@testable import IgirCore

@Suite("CandidateMergeSplitValidatorTests")
struct CandidateMergeSplitValidatorTests {
    private static func datToCandidates(_ dat: any DAT) async throws -> [WriteCandidate] {
        let dummy = try await File.fileOf(FileProps(filePath: ""))
        return dat.getGames().map { game in
            WriteCandidate(
                game: game,
                romsWithFiles: game.getRoms().map { ROMWithFiles(rom: $0, inputFile: dummy, outputFile: dummy) }
            )
        }
    }

    private static let missingParentsDat = LogiqxDAT(LogiqxDATProps(
        header: Header(),
        games: [
            Game(GameProps(name: "solo", roms: [ROM()])),
            Game(GameProps(name: "parent", cloneOf: "grandparent", roms: [ROM()])),
            Game(GameProps(name: "child", cloneOf: "parent", roms: [ROM()])),
        ]
    ))

    @Test(arguments: ["fullnonmerged", "nonmerged", "merged"] as [String])
    func returnsNoMissingGamesForNonSplitSets(mergeRoms: String) async throws {
        var props = OptionsProps()
        props.mergeRoms = mergeRoms
        let options = Options(props)
        let candidates = try await Self.datToCandidates(Self.missingParentsDat)
        let missing = await CandidateMergeSplitValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: Self.missingParentsDat, candidates: candidates)
        #expect(missing.isEmpty)
    }

    @Test
    func returnsMissingGamesForSplitSets() async throws {
        var props = OptionsProps()
        props.mergeRoms = "split"
        let options = Options(props)
        let candidates = try await Self.datToCandidates(Self.missingParentsDat)
        let missing = await CandidateMergeSplitValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: Self.missingParentsDat, candidates: candidates)
        #expect(missing == ["grandparent"])
    }

    @Test
    func returnsMissingDeviceRefsWhenNotFullNonMerged() async throws {
        let dat = LogiqxDAT(LogiqxDATProps(
            header: Header(),
            games: [
                Game(GameProps(name: "game one", roms: [ROM()], deviceRef: [DeviceRef(name: "device")])),
                Game(GameProps(name: "device", roms: [ROM(ROMProps(name: "device.rom", size: 1))])),
            ]
        ))
        var props = OptionsProps()
        props.mergeRoms = "split"
        let options = Options(props)
        // Only include "game one" as a candidate — device is missing
        let dummy = try await File.fileOf(FileProps(filePath: ""))
        let candidates = [
            WriteCandidate(
                game: dat.getGames()[0],
                romsWithFiles: [ROMWithFiles(rom: ROM(), inputFile: dummy, outputFile: dummy)]
            ),
        ]
        let missing = await CandidateMergeSplitValidator(options: options, progressBar: ModuleTestSupport.progressBar())
            .validate(dat: dat, candidates: candidates)
        #expect(missing.contains("device"))
    }
}
