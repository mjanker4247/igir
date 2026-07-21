import Foundation

public final class Gzip: ArchiveBase, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".gz", ".tgz"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { false }
}

