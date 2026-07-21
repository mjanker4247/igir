import CIgirZstd
import Foundation

public struct ZstdThreadedCompressorOptions: Sendable {
    public var level: Int
    public var threads: Int

    public init(level: Int = 3, threads: Int = 0) {
        self.level = level
        self.threads = threads
    }
}

public final class ZstdThreadedCompressor: @unchecked Sendable {
    private var handle: OpaquePointer?

    public convenience init(options: ZstdThreadedCompressorOptions = ZstdThreadedCompressorOptions()) throws {
        try self.init(level: options.level, threads: options.threads)
    }

    public init(level: Int = 3, threads: Int = 0) throws {
        guard let h = igir_zstd_compressor_create(Int32(level), Int32(threads)) else {
            throw ZstdError.initializationFailed
        }
        handle = h
    }

    deinit {
        if let handle {
            igir_zstd_compressor_destroy(handle)
        }
    }

    public func compressChunk(_ data: Data) throws -> Data {
        guard let handle else { throw ZstdError.finalized }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { buf in
            igir_zstd_compressor_compress(
                handle,
                buf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                buf.count,
                &outLen,
                &errorMsg
            )
        }
        if result == nil {
            if outLen == 0 && errorMsg == nil { return Data() }
            throw ZstdError.compressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zstd_free(result) }
        return Data(bytes: result!, count: outLen)
    }

    public func end() throws -> Data {
        guard let handle else { throw ZstdError.finalized }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result = igir_zstd_compressor_end(handle, &outLen, &errorMsg)
        self.handle = nil
        guard let result else {
            if outLen == 0 { return Data() }
            throw ZstdError.compressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zstd_free(result) }
        return Data(bytes: result, count: outLen)
    }
}

public final class ZstdDecompressor: @unchecked Sendable {
    private var handle: OpaquePointer?

    public init() throws {
        guard let h = igir_zstd_decompressor_create() else {
            throw ZstdError.initializationFailed
        }
        handle = h
    }

    deinit {
        if let handle {
            igir_zstd_decompressor_destroy(handle)
        }
    }

    public func decompressChunk(_ data: Data) throws -> Data {
        guard let handle else { throw ZstdError.finalized }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { buf in
            igir_zstd_decompressor_decompress(
                handle,
                buf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                buf.count,
                &outLen,
                &errorMsg
            )
        }
        guard let result else {
            throw ZstdError.decompressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zstd_free(result) }
        return Data(bytes: result, count: outLen)
    }

    public func end() throws -> Data {
        guard let handle else { throw ZstdError.finalized }
        var outLen: size_t = 0
        _ = igir_zstd_decompressor_end(handle, &outLen, nil)
        self.handle = nil
        return Data()
    }
}

public enum ZstdError: Error, Sendable {
    case initializationFailed
    case compressionFailed(String)
    case decompressionFailed(String)
    case finalized
}

public enum Zstd {
    public static func version() -> String {
        String(cString: igir_zstd_version())
    }

    public static func compressNonThreaded(_ data: Data, level: Int = 3) throws -> Data {
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { buf in
            igir_zstd_compress_non_threaded(
                buf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                buf.count,
                Int32(level),
                &outLen,
                &errorMsg
            )
        }
        guard let result else {
            throw ZstdError.compressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zstd_free(result) }
        return Data(bytes: result, count: outLen)
    }
}

private func cStringOrDefault(_ ptr: UnsafePointer<CChar>?, default defaultValue: String) -> String {
    guard let ptr else { return defaultValue }
    return String(cString: ptr)
}
