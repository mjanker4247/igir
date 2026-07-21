import Foundation

public final class UPSPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".ups"]
    public static let fileSignature = Data("UPS1".utf8)

    public static func patchFrom(_ file: File) throws -> UPSPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return UPSPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

