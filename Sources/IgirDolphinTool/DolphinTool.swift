import CIgirDolphinTool
import Foundation

public enum ContainerFormat: String, Sendable {
    case gcz = "GCZ"
    case wia = "WIA"
    case rvz = "RVZ"
}

public struct DolphinInfo: Sendable {
    public let inputFile: String
    public let format: ContainerFormat
    public let decompressedSize: UInt64
}

public enum DolphinToolError: Error, Sendable {
    case nativeError(String)
    case unexpectedFormat(String)
    case readAfterClose
}

public final class DolphinReader: @unchecked Sendable {
    private var handle: OpaquePointer?
    private var closed = false

    fileprivate init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit { close() }

    public func read(maxBytes: Int) throws -> Data? {
        guard let handle, !closed else { throw DolphinToolError.readAfterClose }
        var buffer = [UInt8](repeating: 0, count: maxBytes)
        var errorMsg: UnsafeMutablePointer<CChar>?
        let n = igir_dolphin_reader_read(handle, &buffer, maxBytes, &errorMsg)
        if n < 0 {
            defer { if let errorMsg { igir_dolphin_tool_free_string(errorMsg) } }
            throw DolphinToolError.nativeError(cStringOrDefault(errorMsg, default: "read failed"))
        }
        if n == 0 { return nil }
        return Data(buffer.prefix(Int(n)))
    }

    public func close() {
        guard let handle, !closed else { return }
        closed = true
        igir_dolphin_reader_close(handle)
        self.handle = nil
    }
}

public enum DolphinTool {
    public static func info(inputFilename: String) throws -> DolphinInfo {
        var errorMsg: UnsafeMutablePointer<CChar>?
        guard let raw = inputFilename.withCString({ igir_dolphin_tool_info($0, &errorMsg) }) else {
            defer { if let errorMsg { igir_dolphin_tool_free_string(errorMsg) } }
            throw DolphinToolError.nativeError(cStringOrDefault(errorMsg, default: "info failed"))
        }
        defer { igir_dolphin_info_destroy(raw) }

        let formatStr = String(cString: igir_dolphin_info_format(raw))
        guard let format = ContainerFormat(rawValue: formatStr) else {
            throw DolphinToolError.unexpectedFormat(formatStr)
        }

        return DolphinInfo(
            inputFile: String(cString: igir_dolphin_info_input_file(raw)),
            format: format,
            decompressedSize: igir_dolphin_info_decompressed_size(raw)
        )
    }

    public static func openReader(inputFilename: String) throws -> DolphinReader {
        var errorMsg: UnsafeMutablePointer<CChar>?
        let reader = inputFilename.withCString { igir_dolphin_tool_open_reader($0, &errorMsg) }
        guard let reader else {
            defer { if let errorMsg { igir_dolphin_tool_free_string(errorMsg) } }
            throw DolphinToolError.nativeError(cStringOrDefault(errorMsg, default: "open reader failed"))
        }
        return DolphinReader(handle: reader)
    }
}

private func cStringOrDefault(_ ptr: UnsafeMutablePointer<CChar>?, default defaultValue: String) -> String {
    guard let ptr else { return defaultValue }
    return String(cString: ptr)
}
