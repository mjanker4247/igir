import Foundation

public final class PPFPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".ppf"]
    public static let fileSignature = Data("PPF".utf8)

    public static func patchFrom(_ file: File) throws -> PPFPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return PPFPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

