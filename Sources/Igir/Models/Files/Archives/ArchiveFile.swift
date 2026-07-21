import Foundation

/// File wrapper exposing an archive entry.
public final class ArchiveFile: File, @unchecked Sendable {
    private let archiveEntry: any ArchiveEntryProtocol

    public init(_ archiveEntry: any ArchiveEntryProtocol, fileProps: FileProps? = nil) {
        self.archiveEntry = archiveEntry
        super.init(fileProps ?? FileProps(filePath: archiveEntry.getArchive().getFilePath()))
    }

    public func getArchive() -> any Archive { archiveEntry.getArchive() }
    public func getArchiveEntry() -> any ArchiveEntryProtocol { archiveEntry }
}

