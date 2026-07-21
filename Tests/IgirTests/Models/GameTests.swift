import Foundation
import Testing

@testable import IgirCore

@Suite("GameTests")
struct GameTests {
    // MARK: - isBios

    @Test(arguments: [
        ("[BIOS] Nintendo Game Boy Boot ROM (World) (Rev 1)", true),
        ("Tetris (World) (Rev 1)", false),
    ] as [(String, Bool)])
    func isBiosFromName(name: String, expected: Bool) {
        #expect(Game(GameProps(name: name)).getIsBios() == expected)
    }

    @Test(arguments: [true, false])
    func isBiosFromOption(bios: Bool) {
        #expect(Game(GameProps(isBios: bios ? "yes" : "no")).getIsBios() == bios)
    }

    // MARK: - getRoms

    @Test
    func getRomsAlwaysReturnsList() {
        let rom = ROM(ROMProps(name: "name", size: 0, crc32: "00000000"))
        #expect(Game(GameProps(roms: [rom])).getRoms().count == 1)
        #expect(Game().getRoms().isEmpty)
    }

    // MARK: - getRevision
    // Swift returns Int (truncates fractional TOSEC/PS3 versions).

    @Test(arguments: [
        ("Pikmin (Japan) (Rev 1)", 1),
        ("Pikmin (Japan) (Rev 2)", 2),
        ("Pikmin (USA)", 0),
        ("Pikmin (USA) (Rev 1)", 1),
        ("Sonic Adventure (USA) (En,Ja,Fr,De,Es) (Rev A)", 1),
        ("Phantasy Star Online (USA) (En,Ja,Fr,De,Es) (Rev B)", 2),
        ("F1 World Grand Prix for Dreamcast v1.011 (1999)(Video System)(JP)(en)[!]", 1),
        ("F1 World Grand Prix for Dreamcast v1.000 (1999)(Video System)(PAL)(M4)[!]", 1),
        ("F1 World Grand Prix v1.006 (2000)(Video System)(US)(M4)[!]", 1),
        ("[BIOS] PS3 System Software Update (World) (v4.88)", 4),
        ("[BIOS] PS3 System Software Update (World) (v3.41) (Patch)", 3),
        ("[BIOS] PS3 System Software Update (World) (v0.90) (Tool)", 0),
        ("[BIOS] PS3 System Software Update (World) (v0.91-005) (Tool)", 0),
        ("[BIOS] PS3 System Software Update (World) (v3.41) (Shop)", 3),
        ("[BIOS] PS3 System Software Update (World) (v3.41-1)", 3),
        ("Sol-Feace (USA) (RE2)", 2),
        ("Sonic CD (USA) (RE125)", 125),
    ] as [(String, Int)])
    func getRevision(gameName: String, expectedRevision: Int) {
        #expect(Game(GameProps(name: gameName)).getRevision() == expectedRevision)
    }

    // MARK: - Classification flags

    @Test(arguments: [
        ("Game Boy Camera (USA, Europe) (SGB Enhanced)", false),
        ("Game Boy Camera Gallery 2022, The (World) (Aftermarket) (Homebrew)", true),
    ] as [(String, Bool)])
    func isAftermarket(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isAftermarket() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Isle Quest (World) (v0.1c) (Alpha) (Aftermarket) (Homebrew)", true),
        ("Isolated Warrior (Europe)", false),
    ] as [(String, Bool)])
    func isAlpha(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isAlpha() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("[MIA] Aprilia - DiTech Interface (Unknown) (Unl) [b]", true),
        ("Arcade Classic No. 1 - Asteroids & Missile Command (USA, Europe) (SGB Enhanced)", false),
        ("1942 (U) [C][b1]", true),
        ("007 - The World is Not Enough (U) [C][!]", false),
    ] as [(String, Bool)])
    func isBad(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isBad() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Garfield Labyrinth (Europe) (Beta)", true),
        ("Gargoyle's Quest (Europe) (Rev 1)", false),
    ] as [(String, Bool)])
    func isBeta(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isBeta() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("1942abl", "1942", "bootleg", true),
        ("abattle", "astrof", "bootleg? (Sidam)", true),
        ("acombat3", "astrof", "bootleg (Proel)", true),
        ("aladmdb", nil, "bootleg / Sega", true),
        ("goldnpke", "goldnpkr", "Intercoast (bootleg)", true),
        ("m4hslo", nil, "(bootleg)", true),
        ("mtwinsb", "mtwins", "David Inc. (bootleg)", true),
        ("puckman", nil, "Namco", false),
        ("galaga", nil, "Namco", false),
        ("ghouls", nil, "Capcom", false),
    ] as [(String, String?, String, Bool)])
    func isBootleg(name: String, cloneOf: String?, manufacturer: String, expected: Bool) {
        let game = Game(GameProps(name: name, cloneOf: cloneOf, manufacturer: manufacturer))
        #expect(game.isBootleg() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Grand Prix 500 2 (1990)(Microids)(FR)(Disk 1 of 2)[cr]", true),
        ("Buck Rogers - Countdown to Doomsday v1.0 (1991)(SSI)(Disk 1 of 3)[cr2][FD installed]", true),
        ("Dungeon Master (1987)(FTL)[cr 42-Crew]", true),
        ("221B Baker Street (1986)(Datasoft)(Side B)[cr Digital Gang]", true),
        ("221B Baker Street (1986)(Datasoft)(Side B)", false),
    ] as [(String, Bool)])
    func isCracked(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isCracked() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Pocket Monsters Gin (Japan) (Demo) (Spaceworld 1997) (SGB Enhanced)", true),
        ("Pocket Puyo Puyo Tsuu (Japan) (Rev 1) (SGB Enhanced) (NP)", false),
        ("DK - King of Swing (USA) (Demo) (Kiosk)", true),
        ("Aneboku - Onee-chan wa Bijin 3 Shimai (TG Taikenban) (Unknown)", true),
        ("Camping Mama + Papa - Taikenban (Japan) (Demo)", true),
        ("Ace Attorney Investigations - Miles Edgeworth - Trial Edition (USA) (Rev 1) (Demo) (Nintendo Channel)", true),
        ("Eternal Arcadia (Japan) (Disc 1) (@barai)", true),
        ("Guitar Hero - Warriors of Rock 3.40 IDU FW Update (USA) (Kiosk Demo)", true),
        ("PlayStation Kiosk Demo Disc Version 1.16 (USA)", true),
        ("PS2 Kiosk Q3-Q4 2005 (USA)", true),
        ("PSP System Kiosk Disc 1 (USA)", true),
    ] as [(String, Bool)])
    func isDemo(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isDemo() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        "CX4 (World) (Enhancement Chip)",
        "DSP1 B (World) (Enhancement Chip)",
        "DSP2 (World) (Enhancement Chip)",
        "DSP3 (Japan) (Enhancement Chip)",
        "DSP4 (World) (Enhancement Chip)",
        "ST010 (Japan, USA) (Enhancement Chip)",
        "ST011 (Japan) (Enhancement Chip)",
        "ST018 (Japan) (Enhancement Chip)",
        "Super Game Boy 2 SGB2-CPU (Japan) (Enhancement Chip)",
        "Super Game Boy SGB-CPU (World) (Enhancement Chip)",
    ])
    func isEnhancementChipTrue(name: String) {
        let game = Game(GameProps(name: name))
        #expect(game.isEnhancementChip() == true)
        #expect(game.getIsBios() == false)
        #expect(game.isRetail() == false)
    }

    @Test(arguments: [
        "Legend of Zelda, The - A Link to the Past (Europe)",
        "Super Mario Kart (Europe)",
        "Super Metroid (Europe) (En,Fr,De)",
    ])
    func isEnhancementChipFalse(name: String) {
        let game = Game(GameProps(name: name))
        #expect(game.isEnhancementChip() == false)
        #expect(game.getIsBios() == false)
        #expect(game.isRetail() == true)
    }

    @Test(arguments: [
        ("Black Bass - Lure Fishing (U) [C][f1]", true),
        ("Digimon 2 (Unl) [C]", false),
    ] as [(String, Bool)])
    func isFixed(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isFixed() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Phobos Dere .GB (World) (Aftermarket) (Homebrew)", true),
        ("Picross 2 (Japan) (SGB Enhanced)", false),
    ] as [(String, Bool)])
    func isHomebrew(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isHomebrew() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Gradius - The Interstellar Assault (U) [o1]", true),
        ("Gremlins Unleashed (E) (M6) [C]", false),
    ] as [(String, Bool)])
    func isOverdump(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isOverdump() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Cheetah Men II (Active Enterprises) [!p]", true),
        ("Daffy Duck - Fowl Play (U) [C][!]", false),
    ] as [(String, Bool)])
    func isPendingDump(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isPendingDump() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Doraemon - Aruke Aruke Labyrinth (J) [C][p1][!]", true),
        ("Doraemon 2 (J)", false),
    ] as [(String, Bool)])
    func isPirated(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isPirated() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Aggressive Inline (Europe) (En,Fr,De)", false),
        ("AGB-Parallel Interface Cartridge (Japan) (En) (Program)", true),
        ("AGS Aging Cartridge (World) (Rev 3) (v9.0) (Test Program)", true),
        ("Mars Check Program Version 1.0 (Unknown) (SDK Build) (Set 1)", true),
        ("Nintendo DS - G2D Sample Program (World) (En) (2007-08-21) (SDK)", true),
    ] as [(String, Bool)])
    func isProgram(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isProgram() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Glover (Europe) (En,Fr,De)", false),
        ("Glover 2 (USA) (Proto 1)", true),
        ("ClayFighter 2 (USA) (Proto) (1995-04-28)", true),
        ("Game Boy Gallery 2 (Japan) (Possible Proto) (SGB Enhanced, GB Compatible) (NP)", true),
    ] as [(String, Bool)])
    func isPrototype(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isPrototype() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Aladdin (Europe) (Sample) (SGB Enhanced)", true),
        ("Alfred Chicken (Europe)", false),
    ] as [(String, Bool)])
    func isSample(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isSample() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Driver - You Are The Wheelman (U) (M5) [C][T-Pol_aRPi]", true),
        ("Duck Tales (E) [T+Ger0.2_Star-trans]", true),
        ("Elevator Action EX (J) [C][T+Chi_ROMMAN]", true),
        ("Elevator Action EX (E) (M5) [C][!]", false),
        ("Gameboy Wars 2 (J) [C][T-Eng_TransBRC][a1]", true),
    ] as [(String, Bool)])
    func isTranslated(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.isTranslated() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Dragon Ball Z 3 (USA) (SGB Enhanced) (Unl)", true),
        ("Dragon Ball Z - Gokuu Hishouden (Japan) (SGB Enhanced)", false),
    ] as [(String, Bool)])
    func isUnlicensed(name: String, expected: Bool) {
        #expect(Game(GameProps(name: name)).isUnlicensed() == expected)
    }

    @Test(arguments: [
        ("Suzuki Alstare Extreme Racing (E) (M6) [C][!]", true),
        ("Swamp Thing (U) [!]", true),
        ("Tarzan (U) [t1]", false),
    ] as [(String, Bool)])
    func isVerified(name: String, expected: Bool) {
        #expect(Game(GameProps(name: name)).isVerified() == expected)
    }

    @Test(arguments: [
        ("Gamera - Daikai Jukuchuu Kessen (J) [S][BF]", true),
        ("Gargoyle's Quest - Ghosts'n Goblins (UE) [BF]", true),
        ("Gauntlet II (U) [!]", false),
    ] as [(String, Bool)])
    func hasBungFix(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.hasBungFix() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Smurfs, The (UE) (V1.0) (M4) [h1]", nil, true),
        ("Space Invasion (Unl) [C][hIR]", nil, true),
        ("Super Mario 4 (Unl) [p1][h1C]", nil, true),
        ("1942h", "hack (Two Bit Score)", true),
        ("arbv2", "hack (Steve Braid)", true),
        ("hangly", "hack (Igleck)", true),
        ("komemokos", "hack", true),
        ("m4andycp10_a", "hack?", true),
        ("Survival Kids (U) [C][!]", nil, false),
        ("1942", "Capcom", false),
        ("arb", "AVE Micro Systems", false),
        ("puckman", "Namco", false),
    ] as [(String, String?, Bool)])
    func hasHack(name: String, manufacturer: String?, expected: Bool) {
        let game = Game(GameProps(name: name, manufacturer: manufacturer))
        #expect(game.hasHack() == expected)
        #expect(game.isRetail() == !expected)
    }

    @Test(arguments: [
        ("Taxi 2 (F) [C][t1]", true),
        ("Tenchi o Kurau (J)", false),
        ("Tetris (W) (V1.1) [!]", false),
    ] as [(String, Bool)])
    func hasTrainer(name: String, expected: Bool) {
        let game = Game(GameProps(name: name))
        #expect(game.hasTrainer() == expected)
        #expect(game.isRetail() == !expected)
    }

    // MARK: - Regions / languages

    @Test
    func getRegionsPrefersGameNameOverReleases() {
        let bigBird = Game(GameProps(
            name: "Big Bird's Egg Catch (Japan, USA) (En)",
            release: [
                Release(name: "Big Bird's Egg Catch (Japan, USA) (En)", region: "JPN"),
                Release(name: "Big Bird's Egg Catch (Japan, USA) (En)", region: "USA"),
            ]
        ))
        #expect(bigBird.getRegions() == ["JPN", "USA"])

        let tetris = Game(GameProps(
            name: "Tetris (World) (Rev 1)",
            release: [
                Release(name: "Tetris (World) (Rev 1)", region: "EUR"),
                Release(name: "Tetris (World) (Rev 1)", region: "JPN"),
                Release(name: "Tetris (World) (Rev 1)", region: "USA"),
            ]
        ))
        #expect(tetris.getRegions() == ["WORLD"])

        let tetris2 = Game(GameProps(
            name: "Tetris 2 (USA, Europe) (Rev 1) (SGB Enhanced)",
            release: [Release(name: "Tetris 2 (USA, Europe) (Rev 1) (SGB Enhanced)", region: "EUR")]
        ))
        #expect(tetris2.getRegions() == ["USA", "EUR"])

        let flash = Game(GameProps(
            name: "Tetris Flash (Japan) (SGB Enhanced)",
            release: [Release(name: "Tetris Flash (Japan) (SGB Enhanced)", region: "JPN")]
        ))
        #expect(flash.getRegions() == ["JPN"])
    }

    @Test
    func getLanguagesPrefersNameOverReleaseRegion() {
        #expect(Game(GameProps(
            name: "Choplifter (Japan) (En) (Rev 1)",
            release: [Release(name: "Choplifter (Japan) (En) (Rev 1)", region: "JPN")]
        )).getLanguages() == ["EN"])

        #expect(Game(GameProps(
            name: "Flipull - An Exciting Cube Game (Japan) (En) (Rev 1)",
            release: [Release(name: "Flipull - An Exciting Cube Game (Japan) (En) (Rev 1)", region: "JPN")]
        )).getLanguages() == ["EN"])

        #expect(Game(GameProps(
            name: "Legend of Zelda, The - A Link to the Past (Canada) (Fr)",
            release: [Release(name: "Legend of Zelda, The - A Link to the Past (Canada) (Fr)", region: "CAN")]
        )).getLanguages() == ["FR"])

        #expect(Game(GameProps(
            name: "1080 Snowboarding (Europe) (En,Ja,Fr,De)",
            release: [Release(name: "1080 Snowboarding (Europe) (En,Ja,Fr,De)", region: "EUR")]
        )).getLanguages() == ["EN", "JA", "FR", "DE"])
    }

    @Test
    func getLanguagesFromRegion() {
        #expect(Game(GameProps(
            name: "Punch-Out!! (Europe)",
            release: [Release(name: "Punch-Out!! (Europe)", region: "EUR")]
        )).getLanguages() == ["EN"])

        #expect(Game(GameProps(
            name: "Mike Tyson's Punch-Out!! (Japan, USA) (En) (Rev 1)"
        )).getLanguages() == ["EN"])

        #expect(Game(GameProps(
            name: "Legend of Zelda, The - A Link to the Past (Germany)",
            release: [Release(name: "Legend of Zelda, The - A Link to the Past (Germany)", region: "GER")]
        )).getLanguages() == ["DE"])
    }
}
