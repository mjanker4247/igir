import Foundation

public struct Zip64ExtendedInformation: Sendable {
    public var uncompressedSize: UInt64?
    public var compressedSize: UInt64?
    public var localFileHeaderRelativeOffset: UInt64?
    public var fileDiskStart: UInt32?
}

public enum FileRecordUtil {
    public static func parseExtraFields(_ buffer: Data) -> [UInt16: Data] {
        guard !buffer.isEmpty else { return [:] }
        var extraFields: [UInt16: Data] = [:]
        var position = 0
        while position < buffer.count - 3 {
            let headerId = buffer.readUInt16LE(at: position)
            let dataSize = Int(buffer.readUInt16LE(at: position + 2))
            let start = position + 4
            let end = start + dataSize
            guard end <= buffer.count else { break }
            extraFields[headerId] = buffer.subdata(in: start..<end)
            position = end
        }
        return extraFields
    }

    public static func parseZip64ExtendedInformation(
        _ buffer: Data?,
        originalUncompressedSize: UInt32,
        originalCompressedSize: UInt32,
        originalLocalFileHeaderRelativeOffset: UInt32,
        originalFileDiskStart: UInt16
    ) -> Zip64ExtendedInformation? {
        guard let buffer, !buffer.isEmpty else { return nil }
        var info = Zip64ExtendedInformation()
        var position = 0
        if originalUncompressedSize == 0xffff_ffff {
            info.uncompressedSize = buffer.readUInt64LE(at: position)
            position += 8
        }
        if originalCompressedSize == 0xffff_ffff {
            info.compressedSize = buffer.readUInt64LE(at: position)
            position += 8
        }
        if originalLocalFileHeaderRelativeOffset == 0xffff_ffff {
            info.localFileHeaderRelativeOffset = buffer.readUInt64LE(at: position)
            position += 8
        }
        if originalFileDiskStart == 0xffff {
            info.fileDiskStart = buffer.readUInt32LE(at: position)
        }
        return info
    }
}

public extension Data {
    func readUInt16LE(at offset: Int) -> UInt16 {
        guard offset + 2 <= count else { return 0 }
        return withUnsafeBytes { buf in
            buf.loadUnaligned(fromByteOffset: offset, as: UInt16.self).littleEndian
        }
    }

    func readUInt32LE(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return withUnsafeBytes { buf in
            buf.loadUnaligned(fromByteOffset: offset, as: UInt32.self).littleEndian
        }
    }

    func readUInt64LE(at offset: Int) -> UInt64 {
        guard offset + 8 <= count else { return 0 }
        return withUnsafeBytes { buf in
            buf.loadUnaligned(fromByteOffset: offset, as: UInt64.self).littleEndian
        }
    }

    func readInt32LE(at offset: Int) -> Int32 {
        guard offset + 4 <= count else { return 0 }
        return withUnsafeBytes { buf in
            buf.loadUnaligned(fromByteOffset: offset, as: Int32.self).littleEndian
        }
    }

    func readInt8(at offset: Int) -> Int8 {
        guard offset < count else { return 0 }
        return withUnsafeBytes { buf in
            buf.load(fromByteOffset: offset, as: Int8.self)
        }
    }

    func readUInt32BE(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return withUnsafeBytes { buf in
            buf.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian
        }
    }
}
