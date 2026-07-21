import Foundation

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

        if URLUtil.canParse(filePath) {
            return [try await File.fileOf(filePath: filePath)]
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

            var entries: [ArchiveEntry<Archive>] = []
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
        _ archiveEntry: ArchiveEntry<Archive>,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> ArchiveFile {
        ArchiveFile(
            archiveEntry,
            try await fileFrom(archiveEntry.getFilePath(), checksumBitmask: checksumBitmask, callback: callback)
        )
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
            Logger.shared.warn(
                "\(archive.getFilePath()): failed to parse \(archive.getExtension()) file: \(error)"
            )
            return nil
        }
    }

    private func archiveFromArchiveExtension(_ filePath: String, fileExt: String? = nil) -> [Archive] {
        let ext = fileExt ?? filePath.replacingOccurrences(
            of: #"^.+?(?=(\.[a-zA-Z0-9]+)+$)"#,
            with: "",
            options: .regularExpression
        )
        let lower = ext.lowercased()

        if Zip.extensions.contains(where: { lower.hasSuffix($0) }) { return [Zip(filePath)] }
        if Tar.extensions.contains(where: { lower.hasSuffix($0) }) { return [Tar(filePath)] }
        if Rar.extensions.contains(where: { lower.hasSuffix($0) }) { return [Rar(filePath)] }
        if Gzip.extensions.contains(where: { lower.hasSuffix($0) }) { return [Gzip(filePath)] }
        if SevenZip.extensions.contains(where: { lower.hasSuffix($0) }) { return [SevenZip(filePath)] }
        if ZArchive.extensions.contains(where: { lower.hasSuffix($0) }) { return [ZArchive(filePath)] }
        if ZipSpanned.extensions.contains(where: { lower.hasSuffix($0) }) { return [ZipSpanned(filePath)] }
        if ZipX.extensions.contains(where: { lower.hasSuffix($0) }) { return [ZipX(filePath)] }
        if Cso.extensions.contains(where: { lower.hasSuffix($0) }) { return [Cso(filePath)] }
        if Dax.extensions.contains(where: { lower.hasSuffix($0) }) { return [Dax(filePath)] }
        if Zso.extensions.contains(where: { lower.hasSuffix($0) }) { return [Zso(filePath)] }
        if Gcz.extensions.contains(where: { lower.hasSuffix($0) }) { return [Gcz(filePath)] }
        if Rvz.extensions.contains(where: { lower.hasSuffix($0) }) { return [Rvz(filePath)] }
        if Wia.extensions.contains(where: { lower.hasSuffix($0) }) { return [Wia(filePath)] }
        if Chd.extensions.contains(where: { lower.hasSuffix($0) }) {
            return [ChdBinCue(filePath), ChdGdi(filePath), ChdRaw(filePath)]
        }
        if NkitIso.extensions.contains(where: { lower.hasSuffix($0) }) { return [NkitIso(filePath)] }
        return []
    }

    private func entriesFromArchiveSignature(
        _ filePath: String,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback?
    ) async throws -> [ArchiveEntry<Archive>]? {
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

        var entries: [ArchiveEntry<Archive>] = []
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
            Zip.extensions + Tar.extensions + Rar.extensions + Gzip.extensions +
            SevenZip.extensions + ZArchive.extensions + ZipSpanned.extensions + ZipX.extensions +
            Cso.extensions + Dax.extensions + Zso.extensions +
            Gcz.extensions + Rvz.extensions + Wia.extensions + Chd.extensions + NkitIso.extensions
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
