import Foundation

public final class APSN64Patch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".aps"]

    public static func patchFrom(_ file: File) throws -> APSN64Patch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return APSN64Patch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

