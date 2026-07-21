import Foundation
import IgirZlib
import IgirZstd

/// Protect against extracting a zip bomb.
public struct ZipBombProtector {
    private let expectedBytes: UInt64
    private var readBytes: UInt64 = 0

    public init(expectedBytes: UInt64) {
        self.expectedBytes = expectedBytes
    }

    public mutating func transform(_ chunk: Data) throws -> Data {
        readBytes += UInt64(chunk.count)
        if readBytes > expectedBytes {
            throw ZipError.zipBombExceeded(expected: expectedBytes)
        }
        return chunk
    }
}

public enum ZipDecompression {
    public static func decompress(
        _ compressed: Data,
        method: CompressionMethod,
        expectedSize: UInt64
    ) throws -> Data {
        var protector = ZipBombProtector(expectedBytes: expectedSize)
        switch method {
        case .store:
            return try protector.transform(compressed)
        case .deflate:
            return try protector.transform(try Zlib.inflateRaw(compressed))
        case .zstd, .zstdDeprecated:
            return try protector.transform(decompressZstd(compressed))
        default:
            let name = compressionMethodInverted[method.rawValue] ?? "\(method.rawValue)"
            throw ZipError.unsupportedCompressionMethod(name)
        }
    }

    private static func decompressZstd(_ data: Data) throws -> Data {
        let decompressor = try ZstdDecompressor()
        let result = try decompressor.decompressChunk(data)
        _ = try decompressor.end()
        return result
    }
}
