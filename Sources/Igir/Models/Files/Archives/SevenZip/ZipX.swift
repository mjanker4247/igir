import Foundation

public final class ZipX: SevenZipLib, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".zipx"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }
}

