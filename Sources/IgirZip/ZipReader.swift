import Foundation

/// Pure Swift zip reader supporting STORE, DEFLATE, and ZSTD compression methods.
public final class ZipReader: @unchecked Sendable {
    public let zipFilePath: String

    private var cachedCentralDirectory: [CentralDirectoryFileHeader]?
    private var cachedEOCD: EndOfCentralDirectory?

    public init(zipFilePath: String) {
        self.zipFilePath = zipFilePath
    }

    public func centralDirectoryFileHeaders() throws -> [CentralDirectoryFileHeader] {
        if let cachedCentralDirectory { return cachedCentralDirectory }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        let eocd = try endOfCentralDirectoryRecordFromFileHandle(handle)
        let headers = try CentralDirectoryFileHeader.centralDirectoryFromFileHandle(
            zipFilePath: zipFilePath,
            handle: handle,
            eocd: eocd
        )
        cachedCentralDirectory = headers
        return headers
    }

    public func archiveExtraDataRecord() throws -> ArchiveExtraDataRecord? {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        let endOfLocalFiles = try endOfLocalFiles(handle: handle)
        return try ArchiveExtraDataRecord.fromFileHandle(handle, at: endOfLocalFiles)
    }

    private func endOfLocalFiles(handle: FileHandle) throws -> UInt64 {
        let headers = try centralDirectoryFileHeaders()
        guard !headers.isEmpty else { return 0 }

        let last = headers.max(by: {
            $0.localFileHeaderRelativeOffsetResolved() < $1.localFileHeaderRelativeOffsetResolved()
        })!

        let lfh = try LocalFileHeader.fromFileHandle(last, handle: handle)
        var dataEnd = lfh.getLocalFileDataRelativeOffset() + lfh.compressedSizeResolved()
        if lfh.hasDataDescriptor() {
            let descriptor = try DataDescriptor.fromFileHandle(
                handle,
                at: dataEnd,
                isZip64: lfh.versionNeeded >= 45
            )
            dataEnd += UInt64(descriptor.raw.count)
        }
        return dataEnd
    }

    private func assertValidMagicNumber(_ handle: FileHandle) throws {
        try handle.seek(toOffset: 0)
        guard let magic = try handle.read(upToCount: 4) else {
            throw ZipError.unknownMagicNumber("")
        }
        if magic != LocalFileHeader.signature
            && magic != EndOfCentralDirectory.recordSignature
            && magic != DataDescriptor.signature
        {
            throw ZipError.unknownMagicNumber(magic.map { String(format: "%02x", $0) }.joined())
        }
    }

    public func endOfCentralDirectoryRecord() throws -> EndOfCentralDirectory {
        if let cachedEOCD { return cachedEOCD }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        return try endOfCentralDirectoryRecordFromFileHandle(handle)
    }

    private func endOfCentralDirectoryRecordFromFileHandle(_ handle: FileHandle) throws -> EndOfCentralDirectory {
        if let cachedEOCD { return cachedEOCD }
        try assertValidMagicNumber(handle)
        let eocd = try EndOfCentralDirectory.fromFileHandle(handle)
        cachedEOCD = eocd
        return eocd
    }
}
