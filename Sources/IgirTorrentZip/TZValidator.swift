import Foundation
import IgirZlib
import IgirZip

public enum ValidationResult: Int, Sendable {
    case validTorrentZip = 1
    case validRvZstd = 2
    case invalid = 3
}

/// Validate TorrentZip / RVZSTD archives against the deterministic profile.
public enum TZValidator {
    public static func validate(_ zipReader: ZipReader) async throws -> ValidationResult {
        let eocd = try zipReader.endOfCentralDirectoryRecord()
        let format: TorrentZipFormat?
        if eocd.comment.hasPrefix(TorrentZipFormat.torrentZip.commentPrefix),
           eocd.comment.count == TorrentZipFormat.torrentZip.commentLength
        {
            format = .torrentZip
        } else if eocd.comment.hasPrefix(TorrentZipFormat.rvzstd.commentPrefix),
                  eocd.comment.count == TorrentZipFormat.rvzstd.commentLength
        {
            format = .rvzstd
        } else {
            format = nil
        }

        guard let format else { return .invalid }

        if eocd.diskNumber != 0
            || eocd.centralDirectoryDiskStart != 0
            || eocd.centralDirectoryDiskRecordsCount != eocd.centralDirectoryTotalRecordsCount
        {
            return .invalid
        }

        if let zip64 = eocd.zip64Record {
            if zip64.diskNumber != 0
                || zip64.centralDirectoryDiskStart != 0
                || zip64.centralDirectoryDiskRecordsCount != zip64.centralDirectoryTotalRecordsCount
                || !zip64.comment.isEmpty
                || zip64.versionMadeBy != 45
                || zip64.versionNeeded != 45
            {
                return .invalid
            }
        }

        let headers = try zipReader.centralDirectoryFileHeaders()
        let isRvZstd = format == .rvzstd

        for cd in headers {
            if !validateCentralDirectoryHeader(cd, isRvZstd: isRvZstd) {
                return .invalid
            }
        }

        let names = headers.map { $0.fileNameResolved() }
        let sorted = names.sorted(by: TorrentZipPath.lessThan)
        if names != sorted { return .invalid }

        let cdCRC = headers.reduce(UInt32(0)) { Zlib.crc32($1.raw, seed: $0) }
        if eocd.comment != format.archiveComment(centralDirectoryCRC32: cdCRC) {
            return .invalid
        }

        var expectedOffset: UInt64 = 0
        for cd in headers {
            let lfh = try cd.localFileHeader()
            if lfh.getLocalFileDataRelativeOffset()
                != cd.localFileHeaderRelativeOffsetResolved() + UInt64(lfh.raw.count)
            {
                return .invalid
            }
            if cd.localFileHeaderRelativeOffsetResolved() != expectedOffset {
                return .invalid
            }
            expectedOffset += UInt64(lfh.raw.count) + lfh.compressedSizeResolved()
            if !validateLocalFileHeader(lfh, against: cd) {
                return .invalid
            }
        }

        if expectedOffset != eocd.centralDirectoryOffsetResolved() {
            return .invalid
        }

        return isRvZstd ? .validRvZstd : .validTorrentZip
    }

    private static func validateCentralDirectoryHeader(
        _ cd: CentralDirectoryFileHeader,
        isRvZstd: Bool
    ) -> Bool {
        if isRvZstd {
            if cd.compressionMethod != .zstd && cd.compressionMethod != .store { return false }
        } else if cd.compressionMethod != .deflate {
            return false
        }

        let versionOk = (cd.compressionMethod == .deflate
            && cd.versionNeeded == (cd.zip64ExtendedInformation == nil ? 20 : 45))
            || (cd.compressionMethod == .zstd && cd.versionNeeded == 63)
            || (cd.compressionMethod == .store
                && cd.versionNeeded == (cd.zip64ExtendedInformation == nil ? 20 : 45))
        if !versionOk { return false }

        let flagOk = cd.generalPurposeBitFlag == 0x0002
            || (cd.generalPurposeBitFlag == 0x0802 && !CP437Encoder.canEncode(cd.fileNameResolved()))
        if !flagOk { return false }

        let timeOk = (cd.compressionMethod == .deflate
            && cd.fileModificationTime == TorrentZipFormat.torrentZip.fileModificationTime
            && cd.fileModificationDate == TorrentZipFormat.torrentZip.fileModificationDate)
            || ((cd.compressionMethod == .zstd || cd.compressionMethod == .store)
                && cd.fileModificationTime == 0 && cd.fileModificationDate == 0)
        if !timeOk { return false }

        if cd.compressionMethod == .store && cd.uncompressedSize != 0 { return false }
        if cd.fileNameResolved().contains("\\") { return false }
        if !(cd.extraFields.isEmpty || (cd.extraFields.count == 1 && cd.extraFields[0x0001] != nil)) {
            return false
        }
        if !cd.fileComment.isEmpty { return false }
        if cd.fileDiskStart != 0 { return false }
        if cd.internalFileAttributes != 0 { return false }
        if cd.externalFileAttributes != 0 { return false }

        return true
    }

    private static func validateLocalFileHeader(
        _ lfh: LocalFileHeader,
        against cd: CentralDirectoryFileHeader
    ) -> Bool {
        let versionOk = lfh.versionNeeded == cd.versionNeeded
            || (lfh.zip64ExtendedInformation == nil
                && cd.zip64ExtendedInformation != nil
                && cd.versionNeeded == 45)
        if !versionOk { return false }
        if lfh.generalPurposeBitFlag != cd.generalPurposeBitFlag { return false }
        if lfh.compressionMethod != cd.compressionMethod { return false }
        if lfh.fileModificationTime != cd.fileModificationTime { return false }
        if lfh.fileModificationDate != cd.fileModificationDate { return false }
        if lfh.uncompressedCrc32 != cd.uncompressedCrc32 { return false }
        if lfh.fileNameResolved() != cd.fileNameResolved() { return false }
        if !(lfh.extraFields.isEmpty || (lfh.extraFields.count == 1 && lfh.extraFields[0x0001] != nil)) {
            return false
        }
        return true
    }
}
