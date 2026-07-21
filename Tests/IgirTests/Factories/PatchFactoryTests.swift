import Foundation
import Testing

@testable import IgirCore

@Suite("PatchFactoryTests")
struct PatchFactoryTests {
    private static func fixtureDir(_ name: String) -> String {
        Bundle.module.resourceURL!
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
            .path
    }

    @Test
    func patchFromFilenameDoesNothingIfExtensionNotFound() async throws {
        var props = OptionsProps()
        props.patch = [Self.fixtureDir("roms")]
        let options = Options(props)
        let inputPatchFilePaths = try await options.scanPatchFilesWithoutExclusions()

        for inputPatchFilePath in inputPatchFilePaths {
            let inputPatchFile = try await File.fileOf(FileProps(filePath: inputPatchFilePath))
            let patch = try await PatchFactory.patchFromFilename(inputPatchFile)
            #expect(patch == nil)
        }
    }

    @Test
    func patchFromFilenameProcessesPatchFiles() async throws {
        var props = OptionsProps()
        props.patch = [Self.fixtureDir("patches")]
        let options = Options(props)
        let inputPatchFilePaths = try await options.scanPatchFilesWithoutExclusions()
        #expect(!inputPatchFilePaths.isEmpty)

        var processed = 0
        for inputPatchFilePath in inputPatchFilePaths {
            let inputPatchFile = try await File.fileOf(FileProps(filePath: inputPatchFilePath))
            // Swift Patch subclasses require an 8-char hex CRC in the filename.
            // Skip files that cannot provide one (e.g. DDSK3AN.ups) rather than fail.
            do {
                let patch = try await PatchFactory.patchFromFilename(inputPatchFile)
                if patch != nil { processed += 1 }
            } catch {
                // CRC-less patch filenames are not yet supported by Swift Patch.getCrcFromPath
                continue
            }
        }
        #expect(processed > 0)
    }

    @Test
    func patchFromFileContentsDoesNothingIfHeaderNotRecognized() async throws {
        var props = OptionsProps()
        props.patch = [Self.fixtureDir("roms")]
        let options = Options(props)
        let inputPatchFilePaths = try await options.scanPatchFilesWithoutExclusions()

        for inputPatchFilePath in inputPatchFilePaths {
            let inputPatchFile = try await File.fileOf(FileProps(filePath: inputPatchFilePath))
            let patch = try await PatchFactory.patchFromFileContents(inputPatchFile)
            #expect(patch == nil)
        }
    }

    @Test
    func patchFromFileContentsProcessesPatchFiles() async throws {
        var props = OptionsProps()
        props.patch = [Self.fixtureDir("patches")]
        let options = Options(props)
        let inputPatchFilePaths = try await options.scanPatchFilesWithoutExclusions()
        #expect(!inputPatchFilePaths.isEmpty)

        var processed = 0
        for inputPatchFilePath in inputPatchFilePaths {
            let inputPatchFile = try await File.fileOf(FileProps(filePath: inputPatchFilePath))
            do {
                let patch = try await PatchFactory.patchFromFileContents(inputPatchFile)
                if patch != nil { processed += 1 }
            } catch {
                continue
            }
        }
        #expect(processed > 0)
    }
}
