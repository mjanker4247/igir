import Foundation

public final class NinjaPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".ninja"]
    public static let fileSignature = Data()

    public static func patchFrom(_ file: File) throws -> NinjaPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return NinjaPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

