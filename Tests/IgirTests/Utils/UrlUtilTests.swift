import Foundation
import IgirCore
import Testing

/// No TypeScript UrlUtil test file exists; these cover `UrlUtil.canParse` against the Swift API.
@Suite("UrlUtil")
struct UrlUtilTests {
    @Test(arguments: [
        "https://example.com",
        "http://localhost:8080/path",
        "file:///tmp/rom.nes",
        "smb://server/share",
    ] as [String])
    func canParseAbsoluteURLs(input: String) {
        #expect(UrlUtil.canParse(input))
    }

    @Test(arguments: [
        "not a url",
        "example.com",
        "/relative/path",
        "",
        "://missing-scheme",
    ] as [String])
    func cannotParseNonURLsWithoutBase(input: String) {
        #expect(!UrlUtil.canParse(input))
    }

    @Test
    func canParseRelativeWithBase() {
        #expect(UrlUtil.canParse("/path", base: "https://example.com"))
        #expect(UrlUtil.canParse("rom.nes", base: "https://example.com/games/"))
    }
}
