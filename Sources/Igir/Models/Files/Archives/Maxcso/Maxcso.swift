import Foundation

open class Maxcso: ArchiveBase, @unchecked Sendable {
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { false }
}

