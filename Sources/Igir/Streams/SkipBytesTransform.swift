import Foundation

/// Drops the first `count` bytes of its input, mirroring the Node transform stream.
public struct SkipBytesTransform: Sendable {
    private var remaining: Int

    public init(count: Int) {
        self.remaining = count
    }

    public mutating func transform(_ chunk: Data) -> Data? {
        if remaining > 0 {
            if chunk.count <= remaining {
                remaining -= chunk.count
                return nil
            }
            let sliced = chunk.subdata(in: remaining..<chunk.count)
            remaining = 0
            return sliced
        }
        return chunk
    }
}
