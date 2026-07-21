import Foundation
import IgirCore
import Testing

@Suite("NullWritable")
struct NullWritableTests {
    @Test
    func discardsWrittenData() {
        let writable = NullWritable()
        writable.write("some data")
        writable.write("more data")
        // No buffered state to assert; just ensure writes do not throw / trap.
        #expect(Bool(true))
    }
}
