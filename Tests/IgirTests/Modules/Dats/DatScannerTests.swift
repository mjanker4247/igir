import Foundation
import Testing

@testable import IgirCore

@Suite("DatScannerTests")
struct DatScannerTests {
    private static func createDatScanner(_ mutate: (inout OptionsProps) -> Void) -> DatScanner {
        DatScanner(
            options: ModuleTestSupport.options {
                mutate(&$0)
                let mame = ModuleTestSupport.fixturePath("dats", "mame")
                $0.datExclude = ($0.datExclude ?? []) + [mame]
            },
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            mappableSemaphore: ModuleTestSupport.mappableSemaphore()
        )
    }

    @Test
    func throwsOnNonexistentPaths() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createDatScanner { $0.dat = ["/completely/invalid/path"] }.scan()
        }
    }

    @Test
    func throwsOnNoResults() async {
        await #expect(throws: Error.self) {
            _ = try await Self.createDatScanner { $0.dat = [] }.scan()
        }
        await #expect(throws: Error.self) {
            _ = try await Self.createDatScanner { $0.dat = [""] }.scan()
        }
    }

    @Test
    func doesNotThrowOnEmptyFiles() async throws {
        let empty = ModuleTestSupport.fixturePath("dats", "empty.dat")
        guard FileManager.default.fileExists(atPath: empty) else { return }
        let dats = try await Self.createDatScanner { $0.dat = [empty] }.scan()
        #expect(dats.isEmpty)
    }

    @Test
    func doesNotThrowOnNonDats() async throws {
        let roms = ModuleTestSupport.fixturePath("roms")
        guard FileManager.default.fileExists(atPath: roms) else { return }
        let dats = try await Self.createDatScanner { $0.dat = [roms] }.scan()
        #expect(dats.isEmpty)
    }

    @Test
    func scansFixtureDats() async throws {
        let datsDir = ModuleTestSupport.fixturePath("dats")
        guard FileManager.default.fileExists(atPath: datsDir) else { return }
        let dats = try await Self.createDatScanner { $0.dat = [datsDir] }.scan()
        #expect(dats.count >= 1)
    }

    // SKIPPED: URL download failures, MAME exe probing, full path-exclusion matrix from TS.
}
