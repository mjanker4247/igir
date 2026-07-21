import CIgirZlib
import Foundation

public enum ZlibCompressionLevel: Int32, Sendable {
    case noCompression = 0
    case bestSpeed = 1
    case bestCompression = 9
    case `default` = -1
}

public enum ZlibFlushMode: Int32, Sendable {
    case noFlush = 0
    case syncFlush = 2
    case fullFlush = 3
    case finish = 4
}

public final class ZlibDeflater: @unchecked Sendable {
    private var handle: OpaquePointer?

    public init(level: ZlibCompressionLevel = .default) throws {
        guard let h = igir_zlib_deflater_create(level.rawValue) else {
            throw ZlibError.initializationFailed
        }
        handle = h
    }

    deinit {
        if let handle {
            igir_zlib_deflater_destroy(handle)
        }
    }

    public func compressChunk(_ data: Data, flush: ZlibFlushMode = .noFlush) throws -> Data {
        guard let handle else { throw ZlibError.finalized }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { buf in
            igir_zlib_deflater_compress(
                handle,
                buf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                buf.count,
                flush.rawValue,
                &outLen,
                &errorMsg
            )
        }
        // C returns NULL with outLen==0 when Z_NO_FLUSH produced no output yet.
        if result == nil {
            if outLen == 0 && errorMsg == nil { return Data() }
            throw ZlibError.compressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zlib_free(result) }
        return Data(bytes: result!, count: outLen)
    }

    public func end() throws -> Data {
        guard let handle else { throw ZlibError.finalized }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result = igir_zlib_deflater_end(handle, &outLen, &errorMsg)
        self.handle = nil
        if result == nil {
            if outLen == 0 && errorMsg == nil { return Data() }
            throw ZlibError.compressionFailed(cStringOrDefault(errorMsg, default: "unknown error"))
        }
        defer { igir_zlib_free(result) }
        return Data(bytes: result!, count: outLen)
    }

    public func dispose() {
        guard let handle else { return }
        igir_zlib_deflater_dispose(handle)
        self.handle = nil
    }
}

public enum ZlibError: Error, Sendable {
    case initializationFailed
    case compressionFailed(String)
    case finalized
}

public enum Zlib {
    public static func version() -> String {
        String(cString: igir_zlib_version())
    }

    public static func crc32(_ data: Data, seed: UInt32 = 0) -> UInt32 {
        data.withUnsafeBytes { buf in
            igir_zlib_crc32(buf.baseAddress?.assumingMemoryBound(to: UInt8.self), buf.count, seed)
        }
    }

    /// Decompress raw deflate data (ZIP-style).
    public static func inflateRaw(_ data: Data) throws -> Data {
        guard let inflater = igir_zlib_inflater_create() else {
            throw ZlibError.initializationFailed
        }
        defer { igir_zlib_inflater_destroy(inflater) }
        var outLen: size_t = 0
        var errorMsg: UnsafePointer<CChar>?
        let result: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { buf in
            igir_zlib_inflater_decompress(
                inflater,
                buf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                buf.count,
                &outLen,
                &errorMsg
            )
        }
        guard let result else {
            throw ZlibError.compressionFailed(cStringOrDefault(errorMsg, default: "inflate failed"))
        }
        defer { igir_zlib_free(result) }
        return Data(bytes: result, count: outLen)
    }
}

private func cStringOrDefault(_ ptr: UnsafePointer<CChar>?, default defaultValue: String) -> String {
    guard let ptr else { return defaultValue }
    return String(cString: ptr)
}
