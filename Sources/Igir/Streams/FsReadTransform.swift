import Foundation

public typealias FsReadCallback = @Sendable (Int, Int?) -> Void

/// Tracks how many bytes have been read and calls a callback, mirroring the Node transform stream.
public struct FsReadTransform: Sendable {
    public let callback: FsReadCallback
    private var progress = 0

    public init(_ callback: @escaping FsReadCallback) {
        self.callback = callback
    }

    public mutating func transform(_ chunk: Data) -> Data {
        progress += chunk.count
        callback(progress, nil)
        return chunk
    }
}

/// Convenience pipeline helper for file copy with progress tracking.
public enum FsReadPipeline {
    public static func copy(
        from source: URL,
        to destination: URL,
        chunkSize: Int = Defaults.fileReadingChunkSize,
        callback: FsReadCallback? = nil
    ) async throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }

        var transform = callback.map { FsReadTransform($0) }

        while true {
            let chunk = try input.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            let outChunk = transform.map { var t = $0; return t.transform(chunk) } ?? chunk
            try output.write(contentsOf: outChunk)
        }
    }
}
