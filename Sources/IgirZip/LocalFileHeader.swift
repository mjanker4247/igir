import Foundation

public final class LocalFileHeader: FileRecord, @unchecked Sendable {
    public static let signature = Data([0x50, 0x4b, 0x03, 0x04])
    private static let fixedSize = 30

    public let zipFilePath: String
    private let centralDirectoryFileHeader: CentralDirectoryFileHeader
    public let headerRelativeOffset: UInt64
    public let dataRelativeOffset: UInt64

    private init(
        zipFilePath: String,
        centralDirectoryFileHeader: CentralDirectoryFileHeader,
        headerRelativeOffset: UInt64,
        dataRelativeOffset: UInt64,
        fields: FileRecordFields
    ) {
        self.zipFilePath = zipFilePath
        self.centralDirectoryFileHeader = centralDirectoryFileHeader
        self.headerRelativeOffset = headerRelativeOffset
        self.dataRelativeOffset = dataRelativeOffset
        super.init(fields)
    }

    public static func fromFileHandle(
        _ centralDirectoryFileHeader: CentralDirectoryFileHeader,
        handle: FileHandle
    ) throws -> LocalFileHeader {
        let offset = centralDirectoryFileHeader.localFileHeaderRelativeOffsetResolved()
        try handle.seek(toOffset: offset)
        guard let fixed = try handle.read(upToCount: fixedSize), fixed.count == fixedSize else {
            throw ZipError.invalidCentralDirectorySignature("local file header truncated")
        }

        let versionNeeded = fixed.readUInt16LE(at: 4)
        let generalPurposeBitFlag = fixed.readUInt16LE(at: 6)
        let compressionMethodRaw = fixed.readUInt16LE(at: 8)
        guard let compressionMethod = CompressionMethod(rawValue: compressionMethodRaw) else {
            throw ZipError.unsupportedCompressionMethod("\(compressionMethodRaw)")
        }
        let fileModificationTime = fixed.readUInt16LE(at: 10)
        let fileModificationDate = fixed.readUInt16LE(at: 12)
        let uncompressedCrc32 = fixed.subdata(in: 14..<18)
        let compressedSize = fixed.readUInt32LE(at: 18)
        let uncompressedSize = fixed.readUInt32LE(at: 22)
        let fileNameLength = Int(fixed.readUInt16LE(at: 26))
        let extraFieldLength = Int(fixed.readUInt16LE(at: 28))

        var variable = Data()
        let variableSize = fileNameLength + extraFieldLength
        if variableSize > 0 {
            variable = try handle.read(upToCount: variableSize) ?? Data()
        }

        let fileName = variable.prefix(fileNameLength)
        let extraFields = FileRecordUtil.parseExtraFields(
            variable.subdata(in: fileNameLength..<(fileNameLength + extraFieldLength))
        )
        let zip64 = FileRecordUtil.parseZip64ExtendedInformation(
            extraFields[0x0001],
            originalUncompressedSize: uncompressedSize,
            originalCompressedSize: compressedSize,
            originalLocalFileHeaderRelativeOffset: UInt32(clamping: offset),
            originalFileDiskStart: centralDirectoryFileHeader.fileDiskStart
        )

        let encryptionHeader = (generalPurposeBitFlag & 0x0001) != 0 ? 12 : 0
        let dataOffset = offset + UInt64(fixedSize + variableSize + encryptionHeader)

        let fields = FileRecordFields(
            raw: fixed + variable,
            versionNeeded: versionNeeded,
            generalPurposeBitFlag: generalPurposeBitFlag,
            compressionMethod: compressionMethod,
            fileModificationTime: fileModificationTime,
            fileModificationDate: fileModificationDate,
            uncompressedCrc32: uncompressedCrc32,
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize,
            fileNameLength: UInt16(fileNameLength),
            extraFieldLength: UInt16(extraFieldLength),
            fileName: fileName,
            extraFields: extraFields,
            zip64ExtendedInformation: zip64
        )

        return LocalFileHeader(
            zipFilePath: centralDirectoryFileHeader.zipFilePath,
            centralDirectoryFileHeader: centralDirectoryFileHeader,
            headerRelativeOffset: offset,
            dataRelativeOffset: dataOffset,
            fields: fields
        )
    }

    public func getLocalFileDataRelativeOffset() -> UInt64 {
        dataRelativeOffset
    }

    public func dataDescriptor() throws -> DataDescriptor? {
        guard hasDataDescriptor() else { return nil }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        let position = getLocalFileDataRelativeOffset() + compressedSizeResolved()
        return try DataDescriptor.fromFileHandle(handle, at: position, isZip64: versionNeeded >= 45)
    }

    public override func uncompressedCrc32Number() -> UInt32 {
        hasDataDescriptor()
            ? centralDirectoryFileHeader.uncompressedCrc32Number()
            : super.uncompressedCrc32Number()
    }

    public override func uncompressedCrc32String() -> String {
        hasDataDescriptor()
            ? centralDirectoryFileHeader.uncompressedCrc32String()
            : super.uncompressedCrc32String()
    }

    public override func compressedSizeResolved() -> UInt64 {
        hasDataDescriptor()
            ? centralDirectoryFileHeader.compressedSizeResolved()
            : super.compressedSizeResolved()
    }

    public override func uncompressedSizeResolved() -> UInt64 {
        hasDataDescriptor()
            ? centralDirectoryFileHeader.uncompressedSizeResolved()
            : super.uncompressedSizeResolved()
    }

    public func readCompressedData() throws -> Data {
        let size = Int(compressedSizeResolved())
        guard size > 0 else { return Data() }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        try handle.seek(toOffset: getLocalFileDataRelativeOffset())
        return try handle.read(upToCount: size) ?? Data()
    }

    public func readUncompressedData() throws -> Data {
        let compressed = try readCompressedData()
        return try ZipDecompression.decompress(
            compressed,
            method: compressionMethod,
            expectedSize: uncompressedSizeResolved()
        )
    }
}
