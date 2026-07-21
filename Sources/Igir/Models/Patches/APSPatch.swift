import Foundation

public final class APSPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".aps"]
    public static let fileSignature = Data("APS1".utf8)

    public static func patchFrom(_ file: File) throws -> APSPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return APSPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

