import Foundation

public final class IPSPatch: Patch, @unchecked Sendable {
    public static let supportedExtensions: [String] = [".ips", ".ips32", ".ebp"]
    public static let fileSignatures: [Data] = [Data("PATCH".utf8)]

    public static func patchFrom(_ file: File) throws -> IPSPatch {
        let crcBefore = try getCrcFromPath((file.getExtractedFilePath() as NSString).lastPathComponent)
        return IPSPatch(file: file, crcBefore: crcBefore)
    }

    public override func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }
}

