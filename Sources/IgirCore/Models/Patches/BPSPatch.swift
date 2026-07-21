import Foundation

public final class BPSPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".bps"]
    public static let fileSignature = Data("BPS1".utf8)

    public static func patchFrom(_ file: File) throws -> BPSPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return BPSPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

