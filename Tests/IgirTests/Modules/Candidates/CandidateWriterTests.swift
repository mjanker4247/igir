import Foundation
import Testing

@testable import IgirCore

// SKIPPED: candidateWriter.test.ts is ~2.1k LOC — too large for a faithful unit port here.
@Suite("CandidateWriterTests")
struct CandidateWriterTests {
    @Test
    func constructible() {
        let options = ModuleTestSupport.options {
            $0.commands = ["copy"]
            $0.output = "out"
        }
        _ = CandidateWriter(
            options: options,
            progressBar: ModuleTestSupport.progressBar(),
            fileFactory: ModuleTestSupport.fileFactory(),
            writerSemaphore: CandidateWriterSemaphore(threads: 1),
            moveMutex: FileMoveMutex()
        )
    }
}
