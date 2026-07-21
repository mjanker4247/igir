import Foundation
import Testing

@testable import IgirCore

@Suite("PlaylistCreatorTests")
struct PlaylistCreatorTests {
    @Test
    func doesNothingWhenPlaylistCommandNotProvided() async throws {
        let options = Options()
        let dat = LogiqxDAT(LogiqxDATProps(header: Header()))
        let written = try await PlaylistCreator(options: options, progressBar: ModuleTestSupport.progressBar())
            .write(dat: dat, candidates: [])
        #expect(written.isEmpty)
    }

    @Test
    func doesNothingWithNoCandidates() async throws {
        let options = ModuleTestSupport.options {
            $0.commands = ["playlist"]
            $0.output = "out"
        }
        let dat = LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: "dat"))))
        let written = try await PlaylistCreator(options: options, progressBar: ModuleTestSupport.progressBar())
            .write(dat: dat, candidates: [])
        #expect(written.isEmpty)
    }

    // SKIPPED: TS multi-disc .m3u generation matrix (~590 LOC) needing disc candidates + output paths.
}
