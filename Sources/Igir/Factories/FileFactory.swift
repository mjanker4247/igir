import Foundation
import IgirPackages

public enum CacheMode: Int, Sendable {
    case respectCachedValue = 1
    case ignoreCachedValue = 2
}

/// Factory that produces File and ArchiveEntry objects from filesystem paths.
public final class FileFactory: @unchecked Sendable {
    private let fileCache: FileCache

    public init(fileCache: FileCache) {
        self.fileCache = fileCache
    }

    public func filesFrom(
        _ filePath: String,
        fileChecksumBitmask: Int = ChecksumBitmask.crc32.rawValue,
        entryChecksumBitmask: Int? = nil,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> [File] {
        let entryBitmask = entryChecksumBitmask ?? fileChecksumBitmask

        if UrlUtil.canParse(filePath) {
            return [try await File.fileOf(FileProps(filePath: filePath))]
        }

        if !Self.isExtensionArchive(filePath) {
            if let entries = try await entriesFromArchiveSignature(
                filePath,
                checksumBitmask: entryBitmask,
                callback: callback
            ) {
                return entries
            }
            return [try await fileFrom(filePath, checksumBitmask: fileChecksumBitmask, callback: callback)]
        }

        do {
            let archives = archiveFromArchiveExtension(filePath)
            if archives.isEmpty {
                return [try await fileFrom(filePath, checksumBitmask: fileChecksumBitmask, callback: callback)]
            }

            var entries: [ArchiveEntry<ArchiveBase>] = []
            var wasAnyParsed = false
            for archive in archives {
                if let result = try await entriesFromArchive(
                    archive,
                    checksumBitmask: entryBitmask,
                    cacheMode: .respectCachedValue,
                    callback: callback
                ) {
                    wasAnyParsed = true
                    entries.append(contentsOf: result)
                }
            }
            if !wasAnyParsed {
                return [try await fileFrom(filePath, checksumBitmask: fileChecksumBitmask)]
            }
            return entries
        } catch let error as IgirException where error.message.contains("ENOENT") {
            throw IgirException("file doesn't exist: \(filePath)")
        }
    }

    public func fileFrom(
        _ filePath: String,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback? = nil,
        cacheMode: CacheMode = .respectCachedValue
    ) async throws -> File {
        try await fileCache.getOrComputeFileChecksums(
            filePath,
            checksumBitmask: checksumBitmask,
            callback: callback,
            shouldForceRecompute: cacheMode == .ignoreCachedValue
        )
    }

    public func archiveFileFrom(
        _ archiveEntry: ArchiveEntry<ArchiveBase>,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> ArchiveFile {
        let file = try await fileFrom(archiveEntry.getFilePath(), checksumBitmask: checksumBitmask, callback: callback)
        return ArchiveFile(archiveEntry, fileProps: FileProps(
            filePath: file.getFilePath(),
            size: file.getSize(),
            checksumBitmask: file.getChecksumBitmask(),
            crc32: file.getCrc32(),
            crc32WithoutHeader: file.getCrc32WithoutHeader(),
            md5: file.getMd5(),
            md5WithoutHeader: file.getMd5WithoutHeader(),
            sha1: file.getSha1(),
            sha1WithoutHeader: file.getSha1WithoutHeader(),
            sha256: file.getSha256(),
            sha256WithoutHeader: file.getSha256WithoutHeader(),
            symlinkSource: file.getSymlinkSource(),
            fileHeader: file.getFileHeader(),
            paddings: file.getPaddings(),
            patch: file.getPatch(),
            canBeCandidateInput: file.getCanBeCandidateInput()
        ))
    }

    public func archiveFileFrom(
        _ archiveEntry: any ArchiveEntryProtocol,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> ArchiveFile {
        let file = try await fileFrom(archiveEntry.getArchive().getFilePath(), checksumBitmask: checksumBitmask, callback: callback)
        return ArchiveFile(archiveEntry, fileProps: FileProps(
            filePath: file.getFilePath(),
            size: file.getSize(),
            checksumBitmask: file.getChecksumBitmask(),
            crc32: file.getCrc32(),
            crc32WithoutHeader: file.getCrc32WithoutHeader(),
            md5: file.getMd5(),
            md5WithoutHeader: file.getMd5WithoutHeader(),
            sha1: file.getSha1(),
            sha1WithoutHeader: file.getSha1WithoutHeader(),
            sha256: file.getSha256(),
            sha256WithoutHeader: file.getSha256WithoutHeader(),
            symlinkSource: file.getSymlinkSource(),
            fileHeader: file.getFileHeader(),
            paddings: file.getPaddings(),
            patch: file.getPatch(),
            canBeCandidateInput: file.getCanBeCandidateInput()
        ))
    }

    public func entriesFromArchive<A: Archive>(
        _ archive: A,
        checksumBitmask: Int,
        cacheMode: CacheMode = .respectCachedValue,
        callback: FileChecksums.ReadCallback? = nil,
        shouldForceChecksumCalculation: Bool = false
    ) async throws -> [ArchiveEntry<A>]? {
        do {
            return try await fileCache.getOrComputeArchiveChecksums(
                archive,
                checksumBitmask: checksumBitmask,
                shouldForceRecompute: cacheMode == .ignoreCachedValue,
                callback: callback,
                shouldForceChecksumCalculation: shouldForceChecksumCalculation
            )
        } catch {
            logger.warn(
                "\(archive.getFilePath()): failed to parse \(archive.getExtension()) file: \(error)"
            )
            return nil
        }
    }

    private func archiveFromArchiveExtension(_ filePath: String, fileExt: String? = nil) -> [ArchiveBase] {
        let ext = fileExt ?? filePath.replacingOccurrences(
            of: #"^.+?(?=(\.[a-zA-Z0-9]+)+$)"#,
            with: "",
            options: .regularExpression
        )
        let lower = ext.lowercased()

        if Zip.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Zip(filePath)] }
        if Tar.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Tar(filePath)] }
        if Rar.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Rar(filePath)] }
        if Gzip.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Gzip(filePath)] }
        if SevenZip.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [SevenZip(filePath)] }
        if Z.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Z(filePath)] }
        if ZipSpanned.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [ZipSpanned(filePath)] }
        if ZipX.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [ZipX(filePath)] }
        if Cso.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Cso(filePath)] }
        if Dax.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Dax(filePath)] }
        if Zso.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Zso(filePath)] }
        if Gcz.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Gcz(filePath)] }
        if Rvz.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Rvz(filePath)] }
        if Wia.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [Wia(filePath)] }
        if Chd.getExtensions().contains(where: { lower.hasSuffix($0) }) {
            return [ChdBinCue(filePath), ChdGdi(filePath), ChdRaw(filePath)]
        }
        if NkitIso.getExtensions().contains(where: { lower.hasSuffix($0) }) { return [NkitIso(filePath)] }
        return []
    }

    private func entriesFromArchiveSignature(
        _ filePath: String,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback?
    ) async throws -> [ArchiveEntry<ArchiveBase>]? {
        let signature: FileSignature?
        do {
            let file = try await fileFrom(filePath, checksumBitmask: checksumBitmask, callback: callback)
            signature = try await fileCache.getOrComputeFileSignature(file, callback: callback)
        } catch {
            return nil
        }

        guard let signature else { return nil }

        let archives = archiveFromArchiveExtension(filePath, fileExt: signature.getExtension())
        if archives.isEmpty { return nil }

        var entries: [ArchiveEntry<ArchiveBase>] = []
        var wasAnyParsed = false
        for archive in archives {
            if let result = try await entriesFromArchive(
                archive,
                checksumBitmask: checksumBitmask,
                cacheMode: .respectCachedValue,
                callback: callback
            ) {
                wasAnyParsed = true
                entries.append(contentsOf: result)
            }
        }
        return wasAnyParsed ? entries : nil
    }

    public static func isExtensionArchive(_ filePath: String) -> Bool {
        let lower = filePath.lowercased()
        let allExtensions =
            Zip.getExtensions() + Tar.getExtensions() + Rar.getExtensions() + Gzip.getExtensions() +
            SevenZip.getExtensions() + Z.getExtensions() + ZipSpanned.getExtensions() + ZipX.getExtensions() +
            Cso.getExtensions() + Dax.getExtensions() + Zso.getExtensions() +
            Gcz.getExtensions() + Rvz.getExtensions() + Wia.getExtensions() + Chd.getExtensions() + NkitIso.getExtensions()
        return allExtensions.contains { lower.hasSuffix($0) }
    }

    public func headerFrom(_ file: File) async throws -> ROMHeader? {
        try await fileCache.getOrComputeFileHeader(file)
    }

    public func signatureFrom(
        _ file: File,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> FileSignature? {
        try await fileCache.getOrComputeFileSignature(file, callback: callback)
    }

    public func paddingsFrom(
        _ file: File,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> [ROMPadding] {
        try await fileCache.getOrComputeFilePaddings(file, callback: callback)
    }

    public func tzValidationFrom(
        _ zip: Zip,
        cacheMode: CacheMode = .respectCachedValue
    ) async throws -> ValidationResult {
        try await fileCache.getOrComputeTzValidation(
            zip,
            shouldForceRecompute: cacheMode == .ignoreCachedValue
        )
    }
}

// External archive tools (7z/unrar/chdman) are invoked via Process in archive model implementations.
