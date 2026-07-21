import Foundation

public typealias FsReadCallback = @Sendable (Int, Int?) -> Void

/// Tracks how many bytes have been read and reports progress via a callback.
public struct FsReadTransform: Sendable {
    public let callback: FsReadCallback
    private var progress = 0

    public init(_ callback: @escaping @Sendable (Int, Int?) -> Void) {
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
            let outChunk: Data
            if var t = transform {
                outChunk = t.transform(chunk)
                transform = t
            } else {
                outChunk = chunk
            }
            try output.write(contentsOf: outChunk)
        }
    }
}
