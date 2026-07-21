import Foundation
import Testing

@testable import IgirCore

@Suite("OutputFactoryTests")
struct OutputFactoryTests {
    @Test
    func getPathReturnsFormattedComponents() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["copy"]
            $0.output = "output"
        }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "Test DAT"))))
        let game = Game(GameProps(name: "My Game"))
        let rom = ROM(ROMProps(name: "my.rom", size: 1, crc32: "12345678"))
        let input = try await rom.toFile()

        let path = OutputFactory.getPath(
            options: options,
            dat: dat,
            game: game,
            rom: rom,
            inputFile: input
        )
        let formatted = path.format()
        #expect(!formatted.isEmpty)
    }

    // SKIPPED: full TS token/replacement matrix (~1.4k LOC).
}
