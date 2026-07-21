import Foundation

public struct ChdListedFile: Sendable {
    public let filename: String
    public let size: Int
    public let trackIndex: Int
}

public struct ChdListing: Sendable {
    public let mode: String
    public let tocFilename: String
    public let tocText: String
    public let files: [ChdListedFile]
}

open class Chd: ArchiveBase, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".chd"] }
    public override func getExtension() -> String { ".chd" }
    public override func hasMeaningfulEntryPaths() -> Bool { false }

    public func getInfo() async throws -> ChdmanStub.CHDInfo {
        try await ChdmanStub.info(inputFilename: getFilePath())
    }
}

