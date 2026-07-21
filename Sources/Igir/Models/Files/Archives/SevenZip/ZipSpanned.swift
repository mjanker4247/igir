import Foundation

public final class ZipSpanned: SevenZipLib, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".z01"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }
}

