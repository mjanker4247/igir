import Foundation
import Testing

@testable import IgirCore

@Suite("DatStatusTests")
struct DatStatusTests {
    /// Majority of DATStatus coverage lives in StatusGenerator tests (TS note).
    private static func givenDAT() -> any DAT {
        LogiqxDAT(LogiqxDATProps(
            header: Header(HeaderProps(name: "dat name")),
            games: [
                Game(GameProps(
                    name: "game with multiple ROMs and no releases",
                    roms: [
                        ROM(ROMProps(name: "one.rom", size: 0, crc32: "00000001")),
                        ROM(ROMProps(name: "two.rom", size: 0, crc32: "00000002")),
                    ]
                )),
                Game(GameProps(
                    name: "bios with one ROM and one release",
                    isBios: "yes",
                    release: [Release(name: "USA", region: "USA", language: "EN")],
                    roms: [ROM(ROMProps(name: "three.rom", size: 0, crc32: "00000003"))]
                )),
                Game(GameProps(
                    name: "game with one ROM and multiple releases",
                    release: [
                        Release(name: "USA", region: "USA", language: "EN"),
                        Release(name: "EUR", region: "EUR", language: "EN"),
                        Release(name: "JPN", region: "JPN", language: "JA"),
                    ],
                    roms: [ROM(ROMProps(name: "four.rom", size: 0, crc32: "00000004"))]
                )),
            ]
        ))
    }

    @Test
    func getDATName() {
        let dat = Self.givenDAT()
        let datStatus = DATStatus(options: Options(), dat: dat, candidates: [])
        #expect(datStatus.getDATName() == "dat name")
    }
}
