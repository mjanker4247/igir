import Foundation

public final class DPSPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".dps"]
    public static let fileSignature = Data()

    public static func patchFrom(_ file: File) throws -> DPSPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return DPSPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

