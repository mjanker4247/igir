import Foundation

/// Base protocol for archive file formats.
public protocol Archive: AnyObject, Sendable {
    func getFilePath() -> String
    func getExtension() -> String
    func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool
    func hasMeaningfulEntryPaths() -> Bool
    func getArchiveEntries(
        checksumBitmask: ChecksumBitmask,
        callback: FsReadCallback?,
        shouldForceChecksumCalculation: Bool
    ) async throws -> [any ArchiveEntryProtocol]
    func extractEntryToFile(
        entryPath: String,
        extractedFilePath: String,
        callback: FsReadCallback?
    ) async throws
    func withFilePath(_ filePath: String) -> Self
}

extension Archive {
    public func extractEntryToTempFile<T>(
        entryPath: String,
        callback: @escaping @Sendable (String) async throws -> T
    ) async throws -> T {
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString)
            .appendingPathComponent(FsUtil.makeLegal((entryPath as NSString).lastPathComponent)))
        let tempDir = (tempFile as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(tempDir)) {
            try await FsUtil.mkdir(tempDir, recursive: true)
        }
        try await extractEntryToFile(entryPath: entryPath, extractedFilePath: tempFile, callback: nil)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        return try await callback(tempFile)
    }

    public func extractEntryToStream<T>(
        entryPath: String,
        callback: @escaping @Sendable (FileHandle) async throws -> T,
        start: Int = 0
    ) async throws -> T {
        try await extractEntryToTempFile(entryPath: entryPath) { tempFile in
            let handle = FileHandle(forReadingAtPath: tempFile)!
            defer { try? handle.close() }
            if start > 0 { try handle.seek(toOffset: UInt64(start)) }
            return try await callback(handle)
        }
    }
}

/// Type-erased archive entry reference for protocol use.
public protocol ArchiveEntryProtocol: AnyObject {
    func getArchive() -> any Archive
    func getEntryPath() -> String
    func getFilePath() -> String
    func getExtractedFilePath() -> String
    func getCrc32() -> String?
    func canExtract() -> Bool
}

open class ArchiveBase: Archive, @unchecked Sendable {
    public let filePath: String

    public required init(_ filePath: String) {
        self.filePath = (filePath as NSString).standardizingPath
    }

    open func getFilePath() -> String { filePath }
    open func getExtension() -> String { "" }
    open func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { false }
    open func hasMeaningfulEntryPaths() -> Bool { false }

    open func getArchiveEntries(
        checksumBitmask: ChecksumBitmask,
        callback: FsReadCallback? = nil,
        shouldForceChecksumCalculation: Bool = false
    ) async throws -> [any ArchiveEntryProtocol] {
        throw IgirException("not yet implemented")
    }

    open func extractEntryToFile(
        entryPath: String,
        extractedFilePath: String,
        callback: FsReadCallback? = nil
    ) async throws {
        throw IgirException("not yet implemented")
    }

    open func withFilePath(_ filePath: String) -> Self {
        if filePath == self.filePath { return self }
        return type(of: self).init(filePath)
    }
}
