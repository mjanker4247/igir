import Foundation
import IgirZlib
import IgirZstd
import IgirZip

public enum TorrentZipCompressionMethod: String, Sendable {
    case deflate = "DEFLATE"
    case zstd = "ZSTD"
}

public typealias ProgressCallback = (Int) -> Void

/// Write a TorrentZip file.
public final class TZWriter: @unchecked Sendable {
    private static let localFileHeaderMinLength = 30
    private static let localFileHeaderSignature = Data([0x50, 0x4b, 0x03, 0x04])
    private static let centralDirectorySignature = Data([0x50, 0x4b, 0x01, 0x02])
    private static let zip64EocdSignature = Data([0x50, 0x4b, 0x06, 0x06])
    private static let zip64LocatorSignature = Data([0x50, 0x4b, 0x06, 0x07])
    private static let eocdSignature = Data([0x50, 0x4b, 0x05, 0x06])

    private struct LocalFileHeaderEntry {
        let position: UInt64
        let uncompressedCrc32: UInt32
        let compressedSize: UInt64
        let uncompressedSize: UInt64
        let rawBytes: Data
    }

    private let fileHandle: FileHandle
    private let compressionMethod: TorrentZipCompressionMethod
    private var filePosition: UInt64 = 0
    private var localFileHeaders: [LocalFileHeaderEntry] = []
    private var closed = false

    private init(fileHandle: FileHandle, compressionMethod: TorrentZipCompressionMethod) {
        self.fileHandle = fileHandle
        self.compressionMethod = compressionMethod
    }

    public static func open(
        filePath: String,
        compressionMethod: TorrentZipCompressionMethod
    ) throws -> TZWriter {
        let url = URL(fileURLWithPath: filePath)
        FileManager.default.createFile(atPath: filePath, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        return TZWriter(fileHandle: handle, compressionMethod: compressionMethod)
    }

    public func addStream(
        data: Data,
        filename: String,
        uncompressedSize: UInt64,
        compressorThreads: Int = 1,
        progressCallback: ProgressCallback? = nil
    ) throws {
        let placeholder = uncompressedSize >= 0xffff_ffff
            ? zip64LocalFileHeader(filename: filename, offset: filePosition)
            : localFileHeader(filename: filename)
        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: placeholder)

        var crc32: UInt32 = 0
        var actualUncompressedSize = 0
        var offset = 0
        while offset < data.count {
            let chunk = data.subdata(in: offset..<min(offset + 65536, data.count))
            crc32 = Zlib.crc32(chunk, seed: crc32)
            actualUncompressedSize += chunk.count
            progressCallback?(actualUncompressedSize)
            offset += chunk.count
        }

        let compressed = try compress(data: data, uncompressedSize: uncompressedSize, threads: compressorThreads)
        try fileHandle.seek(toOffset: filePosition + UInt64(placeholder.count))
        try fileHandle.write(contentsOf: compressed)

        let finalHeader = uncompressedSize >= 0xffff_ffff
            ? zip64LocalFileHeader(
                filename: filename,
                offset: filePosition,
                crc32: crc32,
                compressedSize: UInt64(compressed.count),
                uncompressedSize: UInt64(actualUncompressedSize)
            )
            : localFileHeader(
                filename: filename,
                crc32: crc32,
                compressedSize: UInt64(compressed.count),
                uncompressedSize: UInt64(actualUncompressedSize)
            )

        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: finalHeader)

        localFileHeaders.append(LocalFileHeaderEntry(
            position: filePosition,
            uncompressedCrc32: crc32,
            compressedSize: UInt64(compressed.count),
            uncompressedSize: UInt64(actualUncompressedSize),
            rawBytes: finalHeader
        ))
        filePosition += UInt64(finalHeader.count + compressed.count)
    }

    private func compress(data: Data, uncompressedSize: UInt64, threads: Int) throws -> Data {
        if compressionMethod == .deflate {
            let deflater = try ZlibDeflater(level: .bestCompression)
            var output = try deflater.compressChunk(data)
            output += try deflater.end()
            return output
        }
        if uncompressedSize == 0 { return Data() }
        guard threads >= 1 else {
            throw TZWriterError.invalidThreadCount
        }
        let compressor = try ZstdThreadedCompressor(level: 19, threads: threads)
        var output = try compressor.compressChunk(data)
        output += try compressor.end()
        return output
    }

    public func finalize() throws {
        defer { try? close() }
        let cdHeaders = localFileHeaders.map { Self.centralDirectoryFileHeader($0) }
        let cdOffset = filePosition
        let cdConcat = cdHeaders.reduce(into: Data()) { $0.append($1) }
        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: cdConcat)
        filePosition += UInt64(cdConcat.count)

        let isZip64 = cdConcat.count >= 0xffff_ffff
            || cdOffset >= 0xffff_ffff
            || localFileHeaders.count >= 0xffff

        if isZip64 {
            let zip64Offset = filePosition
            let zip64Record = Self.zip64EndOfCentralDirectoryRecord(
                cdConcat, count: localFileHeaders.count, cdOffset: cdOffset
            )
            let zip64Locator = Self.zip64EndOfCentralDirectoryLocator(zip64Offset)
            try fileHandle.seek(toOffset: filePosition)
            try fileHandle.write(contentsOf: zip64Record + zip64Locator)
            filePosition += UInt64(zip64Record.count + zip64Locator.count)
        }

        let eocd = endOfCentralDirectoryHeader(cdConcat, cdOffset: cdOffset)
        try fileHandle.seek(toOffset: filePosition)
        try fileHandle.write(contentsOf: eocd)
        filePosition += UInt64(eocd.count)
    }

    public func close() throws {
        guard !closed else { return }
        closed = true
        try fileHandle.close()
    }

    // MARK: - Header builders (mirrors packages/torrentzip/src/tzWriter.ts)

    private func localFileHeader(
        filename: String,
        crc32: UInt32 = 0,
        compressedSize: UInt64? = nil,
        uncompressedSize: UInt64? = nil
    ) -> Data {
        let isCp437 = CP437Encoder.canEncode(filename)
        let encodedName = isCp437 ? CP437Encoder.encode(filename) : Data(filename.utf8)
        var buffer = Data(count: Self.localFileHeaderMinLength + encodedName.count)
        buffer.replaceSubrange(0..<4, with: Self.localFileHeaderSignature)

        let version: UInt16 = (compressionMethod == .deflate || uncompressedSize == 0) ? 20 : 63
        buffer.writeUInt16LE(version, at: 4)
        buffer.writeUInt16LE(isCp437 ? 0x0002 : 0x0802, at: 6)

        let method: UInt16 = compressionMethod == .deflate ? 8 : (uncompressedSize == 0 ? 0 : 93)
        buffer.writeUInt16LE(method, at: 8)

        if compressionMethod == .deflate {
            buffer.writeUInt16LE(48128, at: 10)
            buffer.writeUInt16LE(8600, at: 12)
        } else {
            buffer.writeUInt16LE(0, at: 10)
            buffer.writeUInt16LE(0, at: 12)
        }

        buffer.writeUInt32LE(crc32, at: 14)
        if (compressedSize ?? 0) >= 0xffff_ffff || (uncompressedSize ?? 0) >= 0xffff_ffff {
            buffer.writeUInt32LE(0xffff_ffff, at: 18)
            buffer.writeUInt32LE(0xffff_ffff, at: 22)
        } else {
            buffer.writeUInt32LE(UInt32(compressedSize ?? 0), at: 18)
            buffer.writeUInt32LE(UInt32(uncompressedSize ?? 0), at: 22)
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
        var header = localFileHeader(
            filename: filename, crc32: crc32,
            compressedSize: compressedSize, uncompressedSize: uncompressedSize
        )
        let extraLen = 20 + (offset >= 0xffff_ffff ? 8 : 0)
        var buffer = Data(count: header.count + extraLen)
        buffer.replaceSubrange(0..<header.count, with: header)
        if buffer.readUInt16LE(at: 4) < 45 { buffer.writeUInt16LE(45, at: 4) }
        buffer.writeUInt16LE(UInt16(extraLen), at: 28)
        var pos = header.count
        buffer.writeUInt16LE(0x0001, at: pos); pos += 2
        buffer.writeUInt16LE(UInt16(extraLen - 4), at: pos); pos += 2
        buffer.writeUInt64LE(uncompressedSize ?? 0, at: pos); pos += 8
        buffer.writeUInt64LE(compressedSize ?? 0, at: pos); pos += 8
        if offset >= 0xffff_ffff {
            buffer.writeUInt64LE(offset, at: pos)
        }
        return buffer
    }

    private static func centralDirectoryFileHeader(_ lfh: LocalFileHeaderEntry) -> Data {
        let fileNameLength = Int(lfh.rawBytes.readUInt16LE(at: 26))
        let needsZip64 = lfh.uncompressedSize >= 0xffff_ffff
            || lfh.compressedSize >= 0xffff_ffff
            || lfh.position >= 0xffff_ffff
        var extraLen = 0
        if needsZip64 {
            extraLen = 4
            if lfh.uncompressedSize >= 0xffff_ffff { extraLen += 8 }
            if lfh.compressedSize >= 0xffff_ffff { extraLen += 8 }
            if lfh.position >= 0xffff_ffff { extraLen += 8 }
        }
        var buffer = Data(count: 46 + fileNameLength + extraLen)
        buffer.replaceSubrange(0..<4, with: centralDirectorySignature)
        buffer.writeUInt16LE(0, at: 4)
        buffer.replaceSubrange(6..<8, with: lfh.rawBytes.subdata(in: 4..<6))
        if extraLen > 0 && buffer.readUInt16LE(at: 6) < 45 { buffer.writeUInt16LE(45, at: 6) }
        buffer.replaceSubrange(8..<28, with: lfh.rawBytes.subdata(in: 6..<26))
        buffer.writeUInt32LE(lfh.uncompressedCrc32, at: 16)
        buffer.writeUInt32LE(UInt32(min(lfh.compressedSize, 0xffff_ffff)), at: 20)
        buffer.writeUInt32LE(UInt32(min(lfh.uncompressedSize, 0xffff_ffff)), at: 24)
        buffer.writeUInt16LE(UInt16(extraLen), at: 30)
        buffer.writeUInt16LE(0, at: 32)
        buffer.writeUInt16LE(0, at: 34)
        buffer.writeUInt16LE(0, at: 36)
        buffer.writeUInt32LE(0, at: 38)
        buffer.writeUInt32LE(UInt32(min(lfh.position, 0xffff_ffff)), at: 42)
        buffer.replaceSubrange(46..<(46 + fileNameLength), with: lfh.rawBytes.subdata(in: 30..<(30 + fileNameLength)))
        if extraLen > 0 {
            var pos = 46 + fileNameLength
            buffer.writeUInt16LE(0x0001, at: pos); pos += 2
            buffer.writeUInt16LE(UInt16(extraLen - 4), at: pos); pos += 2
            if lfh.uncompressedSize >= 0xffff_ffff {
                buffer.writeUInt64LE(lfh.uncompressedSize, at: pos); pos += 8
            }
            if lfh.compressedSize >= 0xffff_ffff {
                buffer.writeUInt64LE(lfh.compressedSize, at: pos); pos += 8
            }
            if lfh.position >= 0xffff_ffff {
                buffer.writeUInt64LE(lfh.position, at: pos)
            }
        }
        return buffer
    }

    private static func zip64EndOfCentralDirectoryRecord(
        _ cd: Data, count: Int, cdOffset: UInt64
    ) -> Data {
        var buffer = Data(count: 56)
        buffer.replaceSubrange(0..<4, with: zip64EocdSignature)
        buffer.writeUInt64LE(44, at: 4)
        buffer.writeUInt16LE(45, at: 12)
        buffer.writeUInt16LE(45, at: 14)
        buffer.writeUInt32LE(0, at: 16)
        buffer.writeUInt32LE(0, at: 20)
        buffer.writeUInt64LE(UInt64(count), at: 24)
        buffer.writeUInt64LE(UInt64(count), at: 32)
        buffer.writeUInt64LE(UInt64(cd.count), at: 40)
        buffer.writeUInt64LE(cdOffset, at: 48)
        return buffer
    }

    private static func zip64EndOfCentralDirectoryLocator(_ zip64Offset: UInt64) -> Data {
        var buffer = Data(count: 20)
        buffer.replaceSubrange(0..<4, with: zip64LocatorSignature)
        buffer.writeUInt32LE(0, at: 4)
        buffer.writeUInt64LE(zip64Offset, at: 8)
        buffer.writeUInt32LE(1, at: 16)
        return buffer
    }

    private func endOfCentralDirectoryHeader(_ cd: Data, cdOffset: UInt64) -> Data {
        let commentLen = compressionMethod == .deflate ? 22 : 15
        var buffer = Data(count: 22 + commentLen)
        buffer.replaceSubrange(0..<4, with: Self.eocdSignature)
        buffer.writeUInt16LE(0, at: 4)
        buffer.writeUInt16LE(0, at: 6)
        buffer.writeUInt16LE(UInt16(min(localFileHeaders.count, 0xffff)), at: 8)
        buffer.writeUInt16LE(UInt16(min(localFileHeaders.count, 0xffff)), at: 10)
        buffer.writeUInt32LE(UInt32(min(cd.count, 0xffff_ffff)), at: 12)
        buffer.writeUInt32LE(UInt32(min(cdOffset, 0xffff_ffff)), at: 16)

        var crc: UInt32 = 0
        for entry in localFileHeaders {
            crc = Zlib.crc32(entry.rawBytes, seed: crc)
        }
        let cdfhCrc = String(format: "%08X", crc)
        let comment = compressionMethod == .deflate
            ? "TORRENTZIPPED-\(cdfhCrc)"
            : "RVZSTD-\(cdfhCrc)"
        buffer.writeUInt32LE(UInt32(comment.count), at: 20)
        buffer.replaceSubrange(22..., with: Data(comment.utf8))
        return buffer
    }
}

public enum TZWriterError: Error, Sendable {
    case invalidThreadCount
}

private extension Data {
    mutating func writeUInt16LE(_ value: UInt16, at offset: Int) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { replaceSubrange(offset..<(offset + 2), with: $0) }
    }

    mutating func writeUInt32LE(_ value: UInt32, at offset: Int) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { replaceSubrange(offset..<(offset + 4), with: $0) }
    }

    mutating func writeUInt64LE(_ value: UInt64, at offset: Int) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { replaceSubrange(offset..<(offset + 8), with: $0) }
    }
}
