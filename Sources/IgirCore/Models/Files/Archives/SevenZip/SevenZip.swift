import Foundation

public final class SevenZip: SevenZipLib, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".7z"] }
    public override func getExtension() -> String { ".7z" }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }
}

