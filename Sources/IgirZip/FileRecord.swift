import Foundation

public enum CompressionMethod: UInt16, Sendable, CaseIterable {
    case store = 0
    case shrunk = 1
    case reducedFactor1 = 2
    case reducedFactor2 = 3
    case reducedFactor3 = 4
    case reducedFactor4 = 5
    case implode = 6
    case deflate = 8
    case deflate64 = 9
    case pkwareImplode = 10
    case bzip2 = 12
    case lzma = 14
    case ibmCmpsc = 16
    case ibmTerse = 18
    case ibmLz77 = 19
    case zstdDeprecated = 20
    case zstd = 93
    case mp3 = 94
    case xz = 95
    case jpegVariant = 96
    case wavpack = 97
    case ppmd = 98
    case aeX = 99
}

public let compressionMethodInverted: [UInt16: String] = Dictionary(
    uniqueKeysWithValues: CompressionMethod.allCases.map { ($0.rawValue, String(describing: $0)) }
)

public struct FileRecordFields: Sendable {
    public let raw: Data
    public let versionNeeded: UInt16
    public let generalPurposeBitFlag: UInt16
    public let compressionMethod: CompressionMethod
    public let fileModificationTime: UInt16
    public let fileModificationDate: UInt16
    public let uncompressedCrc32: Data
    public let compressedSize: UInt32
    public let uncompressedSize: UInt32
    public let fileNameLength: UInt16
    public let extraFieldLength: UInt16
    public let fileName: Data
    public let extraFields: [UInt16: Data]
    public let zip64ExtendedInformation: Zip64ExtendedInformation?
}

/// A zip file record with properties common to local file headers and central directory file headers.
open class FileRecord: @unchecked Sendable {
    public let raw: Data
    public let versionNeeded: UInt16
    public let generalPurposeBitFlag: UInt16
    public let compressionMethod: CompressionMethod
    public let fileModificationTime: UInt16
    public let fileModificationDate: UInt16
    public let uncompressedCrc32: Data
    public let compressedSize: UInt32
    public let uncompressedSize: UInt32
    public let fileNameLength: UInt16
    public let extraFieldLength: UInt16
    public let fileName: Data
    public let extraFields: [UInt16: Data]
    public let zip64ExtendedInformation: Zip64ExtendedInformation?

    public init(_ fields: FileRecordFields) {
        raw = fields.raw
        versionNeeded = fields.versionNeeded
        generalPurposeBitFlag = fields.generalPurposeBitFlag
        compressionMethod = fields.compressionMethod
        fileModificationTime = fields.fileModificationTime
        fileModificationDate = fields.fileModificationDate
        uncompressedCrc32 = fields.uncompressedCrc32
        compressedSize = fields.compressedSize
        uncompressedSize = fields.uncompressedSize
        fileNameLength = fields.fileNameLength
        extraFieldLength = fields.extraFieldLength
        fileName = fields.fileName
        extraFields = fields.extraFields
        zip64ExtendedInformation = fields.zip64ExtendedInformation
    }

    public func fileModificationResolved() -> Date {
        TimestampUtil.parseNtfsExtraTimestamp(extraFields[0x000a])?.modified
            ?? TimestampUtil.parseExtendedTimestamp(extraFields[0x5455])?.modified
            ?? TimestampUtil.parseUnixExtraTimestamp(extraFields[0x5855])?.modified
            ?? TimestampUtil.parseUnixExtraTimestamp(extraFields[0x000d])?.modified
            ?? TimestampUtil.parseInfoZipMacintoshExtraTimestamp(extraFields[0x334d])?.modified
            ?? TimestampUtil.parseDOSTimestamp(fileModificationTime, fileModificationDate)
    }

    public func uncompressedCrc32Number() -> UInt32 {
        uncompressedCrc32.readUInt32LE(at: 0)
    }

    public func uncompressedCrc32String() -> String {
        String(format: "%08x", uncompressedCrc32Number())
    }

    public func compressedSizeResolved() -> UInt64 {
        if let size = zip64ExtendedInformation?.compressedSize { return size }
        let encryptedOverhead: UInt64 = isEncrypted() ? 12 : 0
        return UInt64(compressedSize) - encryptedOverhead
    }

    public func uncompressedSizeResolved() -> UInt64 {
        zip64ExtendedInformation?.uncompressedSize ?? UInt64(uncompressedSize)
    }

    public func fileNameResolved() -> String {
        if let unicodePath = extraFields[0x7075], unicodePath.count > 5 {
            return String(data: unicodePath.subdata(in: 5..<unicodePath.count), encoding: .utf8) ?? ""
        }
        if generalPurposeBitFlag & 0x0800 != 0 {
            return String(data: fileName, encoding: .utf8) ?? ""
        }
        return CP437Decoder.decode(fileName)
    }

    public func isEncrypted() -> Bool {
        generalPurposeBitFlag & 0x0001 != 0
    }

    public func hasDataDescriptor() -> Bool {
        generalPurposeBitFlag & 0x0008 != 0
    }

    public func isDirectory() -> Bool {
        fileNameResolved().hasSuffix("/")
    }
}
