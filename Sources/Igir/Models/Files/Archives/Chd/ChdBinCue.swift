import Foundation

public final class ChdBinCue: Chd, @unchecked Sendable {
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
}

