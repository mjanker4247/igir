import Foundation

public struct Zip64EndOfCentralDirectoryLocator: Sendable {
    public let centralDirectoryDiskStart: UInt32
    public let centralDirectoryOffset: UInt64
    public let diskCount: UInt32
}

public struct Zip64EndOfCentralDirectoryRecord: Sendable {
    public let versionMadeBy: UInt16
    public let versionNeeded: UInt16
    public let diskNumber: UInt32
    public let centralDirectoryDiskStart: UInt32
    public let centralDirectoryDiskRecordsCount: UInt64
    public let centralDirectoryTotalRecordsCount: UInt64
    public let centralDirectorySizeBytes: UInt64
    public let centralDirectoryOffset: UInt64
    public let comment: String
}

/// The end of central directory in a zip file.
public struct EndOfCentralDirectory: Sendable {
    public static let recordSignature = Data([0x50, 0x4b, 0x05, 0x06])
    public static let zip64LocatorSignature = Data([0x50, 0x4b, 0x06, 0x07])
    public static let zip64RecordSignature = Data([0x50, 0x4b, 0x06, 0x06])

    private static let recordSize = 22
    private static let zip64LocatorSize = 20
    private static let zip64RecordSize = 56
    private static let maxSize = 22 + 0xffff

    public let diskNumber: UInt16
    public let centralDirectoryDiskStart: UInt16
    public let centralDirectoryDiskRecordsCount: UInt16
    public let centralDirectoryTotalRecordsCount: UInt16
    public let centralDirectorySizeBytes: UInt32
    public let centralDirectoryOffset: UInt32
    public let comment: String
    public let zip64Locator: Zip64EndOfCentralDirectoryLocator?
    public let zip64Record: Zip64EndOfCentralDirectoryRecord?

    public static func fromFileHandle(_ handle: FileHandle) throws -> EndOfCentralDirectory {
        let fileSize = try handle.seekToEnd()
        let searchStart = max(0, Int(fileSize) - 1 - maxSize)
        let readSize = min(maxSize, Int(fileSize))
        try handle.seek(toOffset: UInt64(searchStart))
        guard let buffer = try handle.read(upToCount: readSize) else {
            throw ZipError.eocdNotFound
        }
        guard let sigRange = buffer.range(of: recordSignature, options: .backwards) else {
            throw ZipError.eocdNotFound
        }
        return try readEndOfCentralDirectoryRecord(
            handle,
            at: UInt64(searchStart) + UInt64(sigRange.lowerBound)
        )
    }

    private static func readEndOfCentralDirectoryRecord(
        _ handle: FileHandle,
        at eocdPosition: UInt64
    ) throws -> EndOfCentralDirectory {
        try handle.seek(toOffset: eocdPosition)
        guard let buffer = try handle.read(upToCount: recordSize), buffer.count == recordSize else {
            throw ZipError.eocdNotFound
        }
        guard buffer.prefix(4) == recordSignature else {
            throw ZipError.eocdNotFound
        }

        let diskNumber = buffer.readUInt16LE(at: 4)
        let centralDirectoryDiskStart = buffer.readUInt16LE(at: 6)
        let centralDirectoryDiskRecordsCount = buffer.readUInt16LE(at: 8)
        let centralDirectoryTotalRecordsCount = buffer.readUInt16LE(at: 10)
        let centralDirectorySizeBytes = buffer.readUInt32LE(at: 12)
        let centralDirectoryOffset = buffer.readUInt32LE(at: 16)
        let commentLength = Int(buffer.readUInt16LE(at: 20))

        var commentBuffer = Data()
        if commentLength > 0 {
            try handle.seek(toOffset: eocdPosition + UInt64(recordSize))
            commentBuffer = try handle.read(upToCount: commentLength) ?? Data()
        }
        let comment = CP437Decoder.decode(commentBuffer)

        var zip64Locator: Zip64EndOfCentralDirectoryLocator?
        var zip64Record: Zip64EndOfCentralDirectoryRecord?

        if centralDirectoryDiskStart == 0xffff
            || centralDirectoryDiskRecordsCount == 0xffff
            || centralDirectoryTotalRecordsCount == 0xffff
            || centralDirectorySizeBytes == 0xffff_ffff
            || centralDirectoryOffset == 0xffff_ffff
        {
            zip64Locator = try readZip64Locator(
                handle,
                at: eocdPosition - UInt64(zip64LocatorSize)
            )
            if zip64Locator?.centralDirectoryDiskStart != 0 || zip64Locator?.diskCount != 1 {
                throw ZipError.multiDiskZip64NotSupported
            }
            zip64Record = try readZip64Record(
                handle,
                at: zip64Locator!.centralDirectoryOffset
            )
        }

        return EndOfCentralDirectory(
            diskNumber: diskNumber,
            centralDirectoryDiskStart: centralDirectoryDiskStart,
            centralDirectoryDiskRecordsCount: centralDirectoryDiskRecordsCount,
            centralDirectoryTotalRecordsCount: centralDirectoryTotalRecordsCount,
            centralDirectorySizeBytes: centralDirectorySizeBytes,
            centralDirectoryOffset: centralDirectoryOffset,
            comment: comment,
            zip64Locator: zip64Locator,
            zip64Record: zip64Record
        )
    }

    private static func readZip64Locator(_ handle: FileHandle, at position: UInt64) throws -> Zip64EndOfCentralDirectoryLocator {
        try handle.seek(toOffset: position)
        guard let buffer = try handle.read(upToCount: zip64LocatorSize), buffer.prefix(4) == zip64LocatorSignature else {
            throw ZipError.zip64LocatorNotFound
        }
        return Zip64EndOfCentralDirectoryLocator(
            centralDirectoryDiskStart: buffer.readUInt32LE(at: 4),
            centralDirectoryOffset: buffer.readUInt64LE(at: 8),
            diskCount: buffer.readUInt32LE(at: 16)
        )
    }

    private static func readZip64Record(_ handle: FileHandle, at position: UInt64) throws -> Zip64EndOfCentralDirectoryRecord {
        try handle.seek(toOffset: position)
        guard let fixed = try handle.read(upToCount: zip64RecordSize), fixed.prefix(4) == zip64RecordSignature else {
            throw ZipError.zip64RecordNotFound
        }
        let eocdSize = fixed.readUInt64LE(at: 4) + 12
        var commentBuffer = Data()
        if eocdSize > 56 {
            commentBuffer = try handle.read(upToCount: Int(eocdSize - 56)) ?? Data()
        }
        return Zip64EndOfCentralDirectoryRecord(
            versionMadeBy: fixed.readUInt16LE(at: 12),
            versionNeeded: fixed.readUInt16LE(at: 14),
            diskNumber: fixed.readUInt32LE(at: 16),
            centralDirectoryDiskStart: fixed.readUInt32LE(at: 20),
            centralDirectoryDiskRecordsCount: fixed.readUInt64LE(at: 24),
            centralDirectoryTotalRecordsCount: fixed.readUInt64LE(at: 32),
            centralDirectorySizeBytes: fixed.readUInt64LE(at: 40),
            centralDirectoryOffset: fixed.readUInt64LE(at: 48),
            comment: CP437Decoder.decode(commentBuffer)
        )
    }

    public func diskNumberResolved() -> UInt64 {
        diskNumber == 0xffff ? UInt64(zip64Record?.diskNumber ?? 0) : UInt64(diskNumber)
    }

    public func centralDirectoryDiskStartResolved() -> UInt64 {
        centralDirectoryDiskStart == 0xffff
            ? UInt64(zip64Record?.centralDirectoryDiskStart ?? 0)
            : UInt64(centralDirectoryDiskStart)
    }

    public func centralDirectoryDiskRecordsCountResolved() -> UInt64 {
        centralDirectoryDiskRecordsCount == 0xffff
            ? zip64Record?.centralDirectoryDiskRecordsCount ?? 0
            : UInt64(centralDirectoryDiskRecordsCount)
    }

    public func centralDirectoryTotalRecordsCountResolved() -> UInt64 {
        centralDirectoryTotalRecordsCount == 0xffff
            ? zip64Record?.centralDirectoryTotalRecordsCount ?? 0
            : UInt64(centralDirectoryTotalRecordsCount)
    }

    public func centralDirectorySizeBytesResolved() -> UInt64 {
        centralDirectorySizeBytes == 0xffff_ffff
            ? zip64Record?.centralDirectorySizeBytes ?? 0
            : UInt64(centralDirectorySizeBytes)
    }

    public func centralDirectoryOffsetResolved() -> UInt64 {
        centralDirectoryOffset == 0xffff_ffff
            ? zip64Record?.centralDirectoryOffset ?? 0
            : UInt64(centralDirectoryOffset)
    }
}

public enum ZipError: Error, Sendable {
    case unknownMagicNumber(String)
    case eocdNotFound
    case zip64LocatorNotFound
    case zip64RecordNotFound
    case multiDiskNotSupported
    case multiDiskZip64NotSupported
    case invalidCentralDirectorySignature(String)
    case invalidDataDescriptor
    case unsupportedCompressionMethod(String)
    case zipBombExceeded(expected: UInt64)
}
