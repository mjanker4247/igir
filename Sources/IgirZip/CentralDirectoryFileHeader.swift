import Foundation

public final class CentralDirectoryFileHeader: FileRecord, @unchecked Sendable {
    public static let signature = Data([0x50, 0x4b, 0x01, 0x02])
    private static let fixedSize = 46

    public let zipFilePath: String
    public let versionMadeBy: UInt16
    public let fileCommentLength: UInt16
    public let fileDiskStart: UInt16
    public let internalFileAttributes: UInt16
    public let externalFileAttributes: UInt32
    public let localFileHeaderRelativeOffset: UInt32
    public let fileComment: Data

    private var cachedLocalFileHeader: LocalFileHeader?

    private init(zipFilePath: String, fields: FileRecordFields, cdfh: CDFHFields) {
        self.zipFilePath = zipFilePath
        versionMadeBy = cdfh.versionMadeBy
        fileCommentLength = cdfh.fileCommentLength
        fileDiskStart = cdfh.fileDiskStart
        internalFileAttributes = cdfh.internalFileAttributes
        externalFileAttributes = cdfh.externalFileAttributes
        localFileHeaderRelativeOffset = cdfh.localFileHeaderRelativeOffset
        fileComment = cdfh.fileComment
        super.init(fields)
    }

    private struct CDFHFields {
        let versionMadeBy: UInt16
        let fileCommentLength: UInt16
        let fileDiskStart: UInt16
        let internalFileAttributes: UInt16
        let externalFileAttributes: UInt32
        let localFileHeaderRelativeOffset: UInt32
        let fileComment: Data
    }

    public static func centralDirectoryFromFileHandle(
        zipFilePath: String,
        handle: FileHandle,
        eocd: EndOfCentralDirectory
    ) throws -> [CentralDirectoryFileHeader] {
        if eocd.diskNumberResolved() != 0 || eocd.centralDirectoryDiskStartResolved() != 0 {
            throw ZipError.multiDiskNotSupported
        }

        var headers: [CentralDirectoryFileHeader] = []
        var position = eocd.centralDirectoryOffsetResolved()
        let count = eocd.centralDirectoryTotalRecordsCountResolved()

        for _ in 0..<count {
            try handle.seek(toOffset: position)
            guard let fixed = try handle.read(upToCount: fixedSize), fixed.count == fixedSize else { break }
            guard fixed.prefix(4) == signature else {
                throw ZipError.invalidCentralDirectorySignature(
                    fixed.prefix(4).map { String(format: "%02x", $0) }.joined()
                )
            }

            let versionMadeBy = fixed.readUInt16LE(at: 4)
            let versionNeeded = fixed.readUInt16LE(at: 6)
            let generalPurposeBitFlag = fixed.readUInt16LE(at: 8)
            let compressionMethodRaw = fixed.readUInt16LE(at: 10)
            guard let compressionMethod = CompressionMethod(rawValue: compressionMethodRaw) else {
                throw ZipError.unsupportedCompressionMethod("\(compressionMethodRaw)")
            }
            let fileModificationTime = fixed.readUInt16LE(at: 12)
            let fileModificationDate = fixed.readUInt16LE(at: 14)
            let uncompressedCrc32 = fixed.subdata(in: 16..<20)
            let compressedSize = fixed.readUInt32LE(at: 20)
            let uncompressedSize = fixed.readUInt32LE(at: 24)
            let fileNameLength = Int(fixed.readUInt16LE(at: 28))
            let extraFieldLength = Int(fixed.readUInt16LE(at: 30))
            let fileCommentLength = Int(fixed.readUInt16LE(at: 32))
            let fileDiskStart = fixed.readUInt16LE(at: 34)
            let internalFileAttributes = fixed.readUInt16LE(at: 36)
            let externalFileAttributes = fixed.readUInt32LE(at: 38)
            let localFileHeaderRelativeOffset = fixed.readUInt32LE(at: 42)

            let variableSize = fileNameLength + extraFieldLength + fileCommentLength
            var variable = Data()
            if variableSize > 0 {
                variable = try handle.read(upToCount: variableSize) ?? Data()
            }

            let fileName = variable.prefix(fileNameLength)
            let extraFields = FileRecordUtil.parseExtraFields(
                variable.subdata(in: fileNameLength..<(fileNameLength + extraFieldLength))
            )
            let fileComment = variable.suffix(fileCommentLength)

            let zip64 = FileRecordUtil.parseZip64ExtendedInformation(
                extraFields[0x0001],
                originalUncompressedSize: uncompressedSize,
                originalCompressedSize: compressedSize,
                originalLocalFileHeaderRelativeOffset: localFileHeaderRelativeOffset,
                originalFileDiskStart: fileDiskStart
            )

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

            headers.append(CentralDirectoryFileHeader(
                zipFilePath: zipFilePath,
                fields: fields,
                cdfh: CDFHFields(
                    versionMadeBy: versionMadeBy,
                    fileCommentLength: UInt16(fileCommentLength),
                    fileDiskStart: fileDiskStart,
                    internalFileAttributes: internalFileAttributes,
                    externalFileAttributes: externalFileAttributes,
                    localFileHeaderRelativeOffset: localFileHeaderRelativeOffset,
                    fileComment: fileComment
                )
            ))

            position += UInt64(fixedSize + variableSize)
        }

        return headers
    }

    public func fileDiskStartResolved() -> UInt32 {
        zip64ExtendedInformation?.fileDiskStart ?? UInt32(fileDiskStart)
    }

    public func localFileHeaderRelativeOffsetResolved() -> UInt64 {
        zip64ExtendedInformation?.localFileHeaderRelativeOffset ?? UInt64(localFileHeaderRelativeOffset)
    }

    public func fileCommentResolved() -> String {
        if let unicode = extraFields[0x6375], unicode.count > 5 {
            return String(data: unicode.subdata(in: 5..<unicode.count), encoding: .utf8) ?? ""
        }
        if generalPurposeBitFlag & 0x0800 != 0 {
            return String(data: fileComment, encoding: .utf8) ?? ""
        }
        return CP437Decoder.decode(fileComment)
    }

    public func localFileHeader() throws -> LocalFileHeader {
        if let cachedLocalFileHeader { return cachedLocalFileHeader }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: zipFilePath))
        defer { try? handle.close() }
        let lfh = try LocalFileHeader.fromFileHandle(self, handle: handle)
        cachedLocalFileHeader = lfh
        return lfh
    }

    public func readCompressedData() throws -> Data {
        try localFileHeader().readCompressedData()
    }

    public func readUncompressedData() throws -> Data {
        try localFileHeader().readUncompressedData()
    }
}
