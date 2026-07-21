import Foundation

/// A data descriptor that follows a local file's data when general purpose bit 3 is set.
public struct DataDescriptor: Sendable {
    public static let signature = Data([0x50, 0x4b, 0x07, 0x08])

    public let raw: Data
    public let signaturePresent: Bool
    public let uncompressedCrc32: Data
    public let compressedSize: UInt64
    public let uncompressedSize: UInt64

    public func uncompressedCrc32Number() -> UInt32 {
        uncompressedCrc32.readUInt32LE(at: 0)
    }

    public func uncompressedCrc32String() -> String {
        String(format: "%08x", uncompressedCrc32Number())
    }

    public static func fromFileHandle(
        _ handle: FileHandle,
        at position: UInt64,
        isZip64: Bool
    ) throws -> DataDescriptor {
        let maxSize = 24
        try handle.seek(toOffset: position)
        guard let buffer = try handle.read(upToCount: maxSize) else {
            throw ZipError.invalidDataDescriptor
        }

        var offset = 0
        let signaturePresent = buffer.count >= 4 && buffer.prefix(4) == signature
        if signaturePresent { offset = 4 }

        let crc = buffer.subdata(in: offset..<min(offset + 4, buffer.count))
        offset += 4

        let compressedSize: UInt64
        let uncompressedSize: UInt64
        if isZip64 {
            compressedSize = buffer.readUInt64LE(at: offset)
            offset += 8
            uncompressedSize = buffer.readUInt64LE(at: offset)
            offset += 8
        } else {
            compressedSize = UInt64(buffer.readUInt32LE(at: offset))
            offset += 4
            uncompressedSize = UInt64(buffer.readUInt32LE(at: offset))
            offset += 4
        }

        return DataDescriptor(
            raw: buffer.prefix(offset),
            signaturePresent: signaturePresent,
            uncompressedCrc32: crc,
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize
        )
    }
}
