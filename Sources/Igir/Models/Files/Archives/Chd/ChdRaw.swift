import Foundation

public final class ChdRaw: Chd, @unchecked Sendable {
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
}

