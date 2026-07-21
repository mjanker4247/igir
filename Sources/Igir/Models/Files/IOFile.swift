import Foundation

/// Readable/writable file handle wrapper.
public final class IOFile: @unchecked Sendable {
    private let pathLike: String
    private var fileHandle: FileHandle?
    private let fileMode: String
    private let fileSize: Int
    private var readPosition = 0

    private init(pathLike: String, fileHandle: FileHandle, fileMode: String, size: Int) {
        self.pathLike = pathLike
        self.fileHandle = fileHandle
        self.fileMode = fileMode
        self.fileSize = size
    }

    public static func fileFrom(_ pathLike: String, mode: String, expectedSize: Int? = nil) async throws -> IOFile {
        let finalMode = mode.hasPrefix("a") ? "r+" : mode
        let handle = FileHandle(forUpdatingAtPath: pathLike) ?? FileHandle(forReadingAtPath: pathLike)
        guard let handle else { throw IgirException("cannot open file: \(pathLike)") }
        let size: Int
        if let expectedSize {
            size = expectedSize
        } else {
            size = Int(await FsUtil.size(pathLike))
        }
        return IOFile(pathLike: pathLike, fileHandle: handle, fileMode: finalMode, size: size)
    }

    public static func fileOfSize(_ pathLike: String, flags: String, size: Int) async throws -> IOFile {
        if await FsUtil.exists(pathLike) {
            try await FsUtil.rm(pathLike, force: true)
        }
        FileManager.default.createFile(atPath: pathLike, contents: Data(count: size))
        return try await fileFrom(pathLike, mode: flags, expectedSize: size)
    }

    public func getPathLike() -> String { pathLike }
    public func isEOF() -> Bool { getPosition() >= getSize() }
    public func getPosition() -> Int { readPosition }
    public func getSize() -> Int { fileSize }

    public func readNext(_ length: Int) async throws -> Data {
        guard let fileHandle else { throw IgirException("file handle closed") }
        let data = fileHandle.readData(ofLength: length)
        readPosition += data.count
        return data
    }

    public func write(_ data: Data) async throws -> Int {
        guard let fileHandle else { throw IgirException("file handle closed") }
        fileHandle.write(data)
        return data.count
    }

    public func seek(to offset: Int) throws {
        guard let fileHandle else { throw IgirException("file handle closed") }
        try fileHandle.seek(toOffset: UInt64(offset))
        readPosition = offset
    }

    public func close() async throws {
        try fileHandle?.close()
        fileHandle = nil
    }
}
