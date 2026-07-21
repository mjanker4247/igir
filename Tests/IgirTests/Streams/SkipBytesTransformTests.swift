import Foundation
import IgirCore
import Testing

@Suite("SkipBytesTransform")
struct SkipBytesTransformTests {
    private func run(count: Int, chunks: [Data]) -> Data {
        var transform = SkipBytesTransform(count: count)
        var out = Data()
        for chunk in chunks {
            if let piece = transform.transform(chunk) {
                out.append(piece)
            }
        }
        return out
    }

    @Test
    func passesEverythingThroughWhenSkippingZeroBytes() {
        let got = run(count: 0, chunks: [Data("hello".utf8), Data(" world".utf8)])
        #expect(String(data: got, encoding: .utf8) == "hello world")
    }

    @Test
    func dropsBytesWithinASingleChunk() {
        let got = run(count: 3, chunks: [Data("hello world".utf8)])
        #expect(String(data: got, encoding: .utf8) == "lo world")
    }

    @Test
    func dropsBytesSpanningMultipleChunks() {
        let got = run(count: 7, chunks: [Data("hello ".utf8), Data("world!".utf8)])
        #expect(String(data: got, encoding: .utf8) == "orld!")
    }

    @Test
    func dropsExactlyOneWholeChunkOnABoundary() {
        let got = run(count: 6, chunks: [Data("hello ".utf8), Data("world".utf8)])
        #expect(String(data: got, encoding: .utf8) == "world")
    }

    @Test
    func emitsNothingWhenSkippingAtLeastTheWholeInput() {
        let got = run(count: 100, chunks: [Data("hello".utf8), Data("world".utf8)])
        #expect(got.isEmpty)
    }
}
