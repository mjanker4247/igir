import Foundation
import IgirZlib
import IgirZstd
import IgirZip

public typealias ProgressCallback = (Int) -> Void

/// Streams a deterministic TorrentZip / RVZSTD archive to disk.
///
/// Callers must add entries in `TorrentZipPath` sort order (see `Zip.createArchive`).
public final class TZWriter: @unchecked Sendable {
    private static let localFileHeaderMinLength = 30
    private static let localFileHeaderSignature: UInt32 = 0x0403_4b50
    private static let centralDirectorySignature: UInt32 = 0x0201_4b50
    private static let zip64EocdSignature: UInt32 = 0x0606_4b50
    private static let zip64LocatorSignature: UInt32 = 0x0706_4b50
    private static let eocdSignature: UInt32 = 0x0605_4b50
    private static let zip64Threshold: UInt64 = 0xffff_ffff

    private struct LocalFileHeaderEntry {
        let filename: String
        let position: UInt64
        let uncompressedCrc32: UInt32
        let compressedSize: UInt64
        let uncompressedSize: UInt64
        let rawBytes: Data
    }

    private let fileHandle: FileHandle
    private let format: TorrentZipFormat
    private var filePosition: UInt64 = 0
    private var localFileHeaders: [LocalFileHeaderEntry] = []
    private var closed = false

    private init(fileHandle: FileHandle, format: TorrentZipFormat) {
        self.fileHandle = fileHandle
        self.format = format
    }

    public static func open(
        filePath: String,
        format: TorrentZipFormat
    ) throws -> TZWriter {
        FileManager.default.createFile(atPath: filePath, contents: nil)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: filePath))
        return TZWriter(fileHandle: handle, format: format)
    }

    /// Compatibility wrapper for older call sites that pass a compression method.
    public static func open(
        filePath: String,
        compressionMethod: TorrentZipCompressionMethod
    ) throws -> TZWriter {
        let format: TorrentZipFormat = compressionMethod == .zstd ? .rvzstd : .torrentZip
        return try open(filePath: filePath, format: format)
    }

    /// Write a complete archive from in-memory entries (sorted + directory-pruned).
    public static func write(
        to filePath: String,
        format: TorrentZipFormat,
        entries: [(filename: String, data: Data)],
        compressorThreads: Int = 1
    ) throws {
        let prepared = TorrentZipPath.sortedTorrentZipOrder(entries.map(\.filename))
        let byName = Dictionary(uniqueKeysWithValues: entries.map {
            (TorrentZipPath.normalize($0.filename), $0.data)
        })
        let writer = try open(filePath: filePath, format: format)
        do {
            for name in prepared {
                guard let data = byName[name] else { continue }
                try writer.addStream(
                    data: data,
                    filename: name,
                    uncompressedSize: UInt64(data.count),
                    compressorThreads: compressorThreads
                )
            }
            try writer.finalize()
        } catch {
            try? writer.close()
            throw error
        }
    }

    public func addStream(
        data: Data,
        filename: String,
        uncompressedSize: UInt64,
        compressorThreads: Int = 1,
        progressCallback: ProgressCallback? = nil
    ) throws {
        let filename = TorrentZipPath.normalize(filename)
        if let previous = localFileHeaders.last,
           !TorrentZipPath.lessThan(previous.filename, filename),
           previous.filename.lowercased() != filename.lowercased()
        {
            throw TZWriterError.entriesNotSorted(previous: previous.filename, current: filename)
        }

        let useZip64 = uncompressedSize >= Self.zip64Threshold
        let placeholder = useZip64
            ? zip64LocalFileHeader(filename: filename, offset: filePosition)
            : localFileHeader(filename: filename)

        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: placeholder)

        let crc32 = crc32(of: data, progressCallback: progressCallback)
        let compressed = try compress(
            data: data,
            uncompressedSize: uncompressedSize,
            threads: compressorThreads
        )

        try fileHandle.seek(toOffset: filePosition + UInt64(placeholder.count))
        try fileHandle.write(contentsOf: compressed)

        let actualUncompressedSize = UInt64(data.count)
        let finalHeader = useZip64
            ? zip64LocalFileHeader(
                filename: filename,
                offset: filePosition,
                crc32: crc32,
                compressedSize: UInt64(compressed.count),
                uncompressedSize: actualUncompressedSize
            )
            : localFileHeader(
                filename: filename,
                crc32: crc32,
                compressedSize: UInt64(compressed.count),
                uncompressedSize: actualUncompressedSize
            )

        guard finalHeader.count == placeholder.count else {
            throw TZWriterError.headerSizeMismatch
        }

        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: finalHeader)

        localFileHeaders.append(LocalFileHeaderEntry(
            filename: filename,
            position: filePosition,
            uncompressedCrc32: crc32,
            compressedSize: UInt64(compressed.count),
            uncompressedSize: actualUncompressedSize,
            rawBytes: finalHeader
        ))
        filePosition += UInt64(finalHeader.count + compressed.count)
    }

    public func finalize() throws {
        defer { try? close() }

        let centralDirectory = localFileHeaders.map(Self.centralDirectoryFileHeader)
        let centralDirectoryBytes = centralDirectory.reduce(into: Data()) { $0.append($1) }
        let cdOffset = filePosition

        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: centralDirectoryBytes)
        filePosition += UInt64(centralDirectoryBytes.count)

        let needsZip64 = centralDirectoryBytes.count >= Self.zip64Threshold
            || cdOffset >= Self.zip64Threshold
            || localFileHeaders.count >= 0xffff

        if needsZip64 {
            let zip64Offset = filePosition
            let zip64Record = Self.zip64EndOfCentralDirectoryRecord(
                size: UInt64(centralDirectoryBytes.count),
                count: localFileHeaders.count,
                cdOffset: cdOffset
            )
            let zip64Locator = Self.zip64EndOfCentralDirectoryLocator(zip64Offset)
            try fileHandle.seek(toOffset: filePosition)
            try fileHandle.write(contentsOf: zip64Record + zip64Locator)
            filePosition += UInt64(zip64Record.count + zip64Locator.count)
        }

        let eocd = endOfCentralDirectoryHeader(
            centralDirectoryBytes: centralDirectoryBytes,
            cdOffset: cdOffset
        )
        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: eocd)
        filePosition += UInt64(eocd.count)
    }

    public func close() throws {
        guard !closed else { return }
        closed = true
        try fileHandle.close()
    }

    // MARK: - Compression / CRC

    private func crc32(of data: Data, progressCallback: ProgressCallback?) -> UInt32 {
        var crc: UInt32 = 0
        var offset = 0
        while offset < data.count {
            let end = min(offset + 65_536, data.count)
            crc = Zlib.crc32(data.subdata(in: offset..<end), seed: crc)
            offset = end
            progressCallback?(offset)
        }
        return crc
    }

    private func compress(data: Data, uncompressedSize: UInt64, threads: Int) throws -> Data {
        switch format {
        case .torrentZip:
            let deflater = try ZlibDeflater(level: .bestCompression)
            var output = try deflater.compressChunk(data)
            output += try deflater.end()
            return output
        case .rvzstd:
            if uncompressedSize == 0 { return Data() }
            guard threads >= 1 else { throw TZWriterError.invalidThreadCount }
            let compressor = try ZstdThreadedCompressor(level: 19, threads: threads)
            var output = try compressor.compressChunk(data)
            output += try compressor.end()
            return output
        }
    }

    // MARK: - Local file headers

    private func encodedFilename(_ filename: String) -> (bytes: Data, utf8: Bool) {
        if CP437Encoder.canEncode(filename) {
            return (CP437Encoder.encode(filename), false)
        }
        return (Data(filename.utf8), true)
    }

    private func localFileHeader(
        filename: String,
        crc32: UInt32 = 0,
        compressedSize: UInt64? = nil,
        uncompressedSize: UInt64? = nil
    ) -> Data {
        let (encodedName, utf8) = encodedFilename(filename)
        var buffer = Data(count: Self.localFileHeaderMinLength + encodedName.count)
        buffer.writeUInt32LE(Self.localFileHeaderSignature, at: 0)

        let version: UInt16 = (format == .torrentZip || uncompressedSize == 0) ? 20 : 63
        buffer.writeUInt16LE(version, at: 4)
        buffer.writeUInt16LE(utf8 ? 0x0802 : 0x0002, at: 6)

        let method: UInt16 = switch format {
        case .torrentZip: 8
        case .rvzstd: uncompressedSize == 0 ? 0 : 93
        }
        buffer.writeUInt16LE(method, at: 8)
        buffer.writeUInt16LE(format.fileModificationTime, at: 10)
        buffer.writeUInt16LE(format.fileModificationDate, at: 12)
        buffer.writeUInt32LE(crc32, at: 14)

        let csize = compressedSize ?? 0
        let usize = uncompressedSize ?? 0
        if csize >= Self.zip64Threshold || usize >= Self.zip64Threshold {
            buffer.writeUInt32LE(0xffff_ffff, at: 18)
            buffer.writeUInt32LE(0xffff_ffff, at: 22)
        } else {
            buffer.writeUInt32LE(UInt32(csize), at: 18)
            buffer.writeUInt32LE(UInt32(usize), at: 22)
        }
        buffer.writeUInt16LE(UInt16(encodedName.count), at: 26)
        buffer.writeUInt16LE(0, at: 28)
        buffer.replaceSubrange(Self.localFileHeaderMinLength..., with: encodedName)
        return buffer
    }

    private func zip64LocalFileHeader(
        filename: String,
        offset: UInt64,
        crc32: UInt32 = 0,
        compressedSize: UInt64? = nil,
        uncompressedSize: UInt64? = nil
    ) -> Data {
        let header = localFileHeader(
            filename: filename,
            crc32: crc32,
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize
        )
        let extraLen = 20 + (offset >= Self.zip64Threshold ? 8 : 0)
        var buffer = Data(count: header.count + extraLen)
        buffer.replaceSubrange(0..<header.count, with: header)
        if buffer.readUInt16LE(at: 4) < 45 {
            buffer.writeUInt16LE(45, at: 4)
        }
        buffer.writeUInt16LE(UInt16(extraLen), at: 28)

        var pos = header.count
        buffer.writeUInt16LE(0x0001, at: pos); pos += 2
        buffer.writeUInt16LE(UInt16(extraLen - 4), at: pos); pos += 2
        buffer.writeUInt64LE(uncompressedSize ?? 0, at: pos); pos += 8
        buffer.writeUInt64LE(compressedSize ?? 0, at: pos); pos += 8
        if offset >= Self.zip64Threshold {
            buffer.writeUInt64LE(offset, at: pos)
        }
        return buffer
    }

    // MARK: - Central directory / EOCD

    private static func centralDirectoryFileHeader(_ lfh: LocalFileHeaderEntry) -> Data {
        let fileNameLength = Int(lfh.rawBytes.readUInt16LE(at: 26))
        let needsZip64 = lfh.uncompressedSize >= zip64Threshold
            || lfh.compressedSize >= zip64Threshold
            || lfh.position >= zip64Threshold

        var extraLen = 0
        if needsZip64 {
            extraLen = 4
            if lfh.uncompressedSize >= zip64Threshold { extraLen += 8 }
            if lfh.compressedSize >= zip64Threshold { extraLen += 8 }
            if lfh.position >= zip64Threshold { extraLen += 8 }
        }

        var buffer = Data(count: 46 + fileNameLength + extraLen)
        buffer.writeUInt32LE(centralDirectorySignature, at: 0)
        buffer.writeUInt16LE(0, at: 4) // version made by
        buffer.replaceSubrange(6..<8, with: lfh.rawBytes.subdata(in: 4..<6))
        if extraLen > 0 && buffer.readUInt16LE(at: 6) < 45 {
            buffer.writeUInt16LE(45, at: 6)
        }
        // flag..usize from local header (offsets 6..<26 → 8..<28)
        buffer.replaceSubrange(8..<28, with: lfh.rawBytes.subdata(in: 6..<26))
        buffer.writeUInt32LE(lfh.uncompressedCrc32, at: 16)
        buffer.writeUInt32LE(UInt32(min(lfh.compressedSize, zip64Threshold)), at: 20)
        buffer.writeUInt32LE(UInt32(min(lfh.uncompressedSize, zip64Threshold)), at: 24)
        buffer.writeUInt16LE(UInt16(fileNameLength), at: 28)
        buffer.writeUInt16LE(UInt16(extraLen), at: 30)
        buffer.writeUInt16LE(0, at: 32) // file comment length
        buffer.writeUInt16LE(0, at: 34) // disk start
        buffer.writeUInt16LE(0, at: 36) // internal attrs
        buffer.writeUInt32LE(0, at: 38) // external attrs
        buffer.writeUInt32LE(UInt32(min(lfh.position, zip64Threshold)), at: 42)
        buffer.replaceSubrange(
            46..<(46 + fileNameLength),
            with: lfh.rawBytes.subdata(in: 30..<(30 + fileNameLength))
        )

        if extraLen > 0 {
            var pos = 46 + fileNameLength
            buffer.writeUInt16LE(0x0001, at: pos); pos += 2
            buffer.writeUInt16LE(UInt16(extraLen - 4), at: pos); pos += 2
            if lfh.uncompressedSize >= zip64Threshold {
                buffer.writeUInt64LE(lfh.uncompressedSize, at: pos); pos += 8
            }
            if lfh.compressedSize >= zip64Threshold {
                buffer.writeUInt64LE(lfh.compressedSize, at: pos); pos += 8
            }
            if lfh.position >= zip64Threshold {
                buffer.writeUInt64LE(lfh.position, at: pos)
            }
        }
        return buffer
    }

    private static func zip64EndOfCentralDirectoryRecord(
        size: UInt64,
        count: Int,
        cdOffset: UInt64
    ) -> Data {
        var buffer = Data(count: 56)
        buffer.writeUInt32LE(zip64EocdSignature, at: 0)
        buffer.writeUInt64LE(44, at: 4)
        buffer.writeUInt16LE(45, at: 12)
        buffer.writeUInt16LE(45, at: 14)
        buffer.writeUInt32LE(0, at: 16)
        buffer.writeUInt32LE(0, at: 20)
        buffer.writeUInt64LE(UInt64(count), at: 24)
        buffer.writeUInt64LE(UInt64(count), at: 32)
        buffer.writeUInt64LE(size, at: 40)
        buffer.writeUInt64LE(cdOffset, at: 48)
        return buffer
    }

    private static func zip64EndOfCentralDirectoryLocator(_ zip64Offset: UInt64) -> Data {
        var buffer = Data(count: 20)
        buffer.writeUInt32LE(zip64LocatorSignature, at: 0)
        buffer.writeUInt32LE(0, at: 4)
        buffer.writeUInt64LE(zip64Offset, at: 8)
        buffer.writeUInt32LE(1, at: 16)
        return buffer
    }

    private func endOfCentralDirectoryHeader(
        centralDirectoryBytes: Data,
        cdOffset: UInt64
    ) -> Data {
        // Spec: CRC-32 of every central directory file header, concatenated.
        let cdCRC = Zlib.crc32(centralDirectoryBytes)
        let comment = format.archiveComment(centralDirectoryCRC32: cdCRC)
        precondition(comment.utf8.count == format.commentLength)

        var buffer = Data(count: 22 + format.commentLength)
        buffer.writeUInt32LE(Self.eocdSignature, at: 0)
        buffer.writeUInt16LE(0, at: 4)
        buffer.writeUInt16LE(0, at: 6)
        buffer.writeUInt16LE(UInt16(min(localFileHeaders.count, 0xffff)), at: 8)
        buffer.writeUInt16LE(UInt16(min(localFileHeaders.count, 0xffff)), at: 10)
        buffer.writeUInt32LE(UInt32(min(centralDirectoryBytes.count, Int(Self.zip64Threshold))), at: 12)
        buffer.writeUInt32LE(UInt32(min(cdOffset, Self.zip64Threshold)), at: 16)
        buffer.writeUInt16LE(UInt16(format.commentLength), at: 20)
        buffer.replaceSubrange(22..., with: Data(comment.utf8))
        return buffer
    }
}

public enum TZWriterError: Error, Sendable, Equatable {
    case invalidThreadCount
    case headerSizeMismatch
    case entriesNotSorted(previous: String, current: String)
}
