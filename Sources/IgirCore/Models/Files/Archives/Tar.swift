import Foundation

public final class Tar: ArchiveBase, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".tar"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }
}

