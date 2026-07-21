import Foundation

public final class VcdiffPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".xdelta", ".vcdiff"]
    public static let fileSignature = Data("VCDIFF".utf8)

    public static func patchFrom(_ file: File) throws -> VcdiffPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return VcdiffPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

