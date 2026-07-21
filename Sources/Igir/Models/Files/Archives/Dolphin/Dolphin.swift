import Foundation

open class Dolphin: ArchiveBase, @unchecked Sendable {
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { false }
}

