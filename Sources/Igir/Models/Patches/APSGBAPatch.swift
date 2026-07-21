import Foundation

public final class APSGBAPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".aps"]

    public static func patchFrom(_ file: File) throws -> APSGBAPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return APSGBAPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

