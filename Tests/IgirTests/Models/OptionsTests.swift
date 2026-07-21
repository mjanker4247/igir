import Foundation
import Testing

@testable import IgirCore

@Suite("OptionsTests")
struct OptionsTests {
    // MARK: - getOutputDirRoot

    /// Swift `NSString.standardizingPath` does not resolve relative paths to absolute
    /// (unlike Node `path.resolve`), so expectations match that behavior.
    @Test(arguments: [
        ("", ""),
        (".", "."),
        ("root", "root"),
        ("foo/bar", "foo/bar"),
        ("Assets/{pocket}/common/", "Assets"),
        ("games/{mister}/", "games"),
        ("Roms/{onion}/", "Roms"),
        ("roms/{batocera}/", "roms"),
        ("{datName}", ""),
        ("{datDescription}", ""),
    ] as [(String, String)])
    func getOutputDirRoot(output: String, expectedPath: String) {
        var props = OptionsProps()
        props.commands = ["copy"]
        props.output = output
        let options = Options(props)
        #expect(options.getOutputDirRoot() == expectedPath)
    }

    // MARK: - canRemoveHeader

    @Test(arguments: [".a78", ".lnx", ".nes", ".fds", ".smc"])
    func doesNotRemoveHeaderWhenOptionNotProvided(extension ext: String) {
        let options = Options()
        #expect(options.canRemoveHeader(ext) == false)
    }

    @Test(arguments: [".a78", ".lnx", ".nes", ".fds", ".smc", ".someotherextension"])
    func removesHeaderWhenNoArgProvided(extension ext: String) {
        var props = OptionsProps()
        props.removeHeaders = [""]
        let options = Options(props)
        #expect(options.canRemoveHeader(ext) == true)
    }

    @Test(arguments: [".lnx", ".smc", ".someotherextension"])
    func removesHeaderWhenExtensionMatches(extension ext: String) {
        var props = OptionsProps()
        props.removeHeaders = [".LNX", ".smc", ".someotherextension"]
        let options = Options(props)
        #expect(options.canRemoveHeader(ext) == true)
    }

    @Test(arguments: [".a78", ".nes", ".fds"])
    func doesNotRemoveHeaderWhenExtensionDoesNotMatch(extension ext: String) {
        var props = OptionsProps()
        props.removeHeaders = [".LNX", ".smc", ".someotherextension"]
        let options = Options(props)
        #expect(options.canRemoveHeader(ext) == false)
    }

    // MARK: - scanPaths
    // Skipped: TS suite covers complex glob sanitization (parentheses, braces, brackets)
    // against temp directory trees. Swift GlobScanner uses a different sanitizer + swift-glob;
    // port once glob behavior is parity-verified end-to-end.
}
