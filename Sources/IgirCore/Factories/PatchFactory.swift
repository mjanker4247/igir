import Algorithms
import Foundation

/// Prevents circular dependencies between Patch and its concrete types.
public enum PatchFactory {
    private struct PatchParser {
        let extensions: [String]
        let fileSignatures: [Data]
        let factory: (File) async throws -> Patch
    }

    private static let patchParsers: [PatchParser] = [
        PatchParser(extensions: APSPatch.supportedExtensions, fileSignatures: [APSPatch.fileSignature], factory: { try APSPatch.patchFrom($0) }),
        PatchParser(extensions: BPSPatch.supportedExtensions, fileSignatures: [BPSPatch.fileSignature], factory: { try BPSPatch.patchFrom($0) }),
        PatchParser(extensions: DPSPatch.supportedExtensions, fileSignatures: [], factory: { try DPSPatch.patchFrom($0) }),
        PatchParser(extensions: IPSPatch.supportedExtensions, fileSignatures: IPSPatch.fileSignatures, factory: { try IPSPatch.patchFrom($0) }),
        PatchParser(extensions: NinjaPatch.supportedExtensions, fileSignatures: [NinjaPatch.fileSignature], factory: { try NinjaPatch.patchFrom($0) }),
        PatchParser(extensions: PPFPatch.supportedExtensions, fileSignatures: [PPFPatch.fileSignature], factory: { try PPFPatch.patchFrom($0) }),
        PatchParser(extensions: UPSPatch.supportedExtensions, fileSignatures: [UPSPatch.fileSignature], factory: { try UPSPatch.patchFrom($0) }),
        PatchParser(extensions: VcdiffPatch.supportedExtensions, fileSignatures: [VcdiffPatch.fileSignature], factory: { try VcdiffPatch.patchFrom($0) }),
    ]

    private static let maxHeaderLengthBytes: Int = patchParsers
        .flatMap(\.fileSignatures)
        .map(\.count)
        .max() ?? 0

    public static func getSupportedExtensions() -> [String] {
        Array(patchParsers.flatMap(\.extensions).uniqued()).sorted()
    }

    public static func patchFromFilename(_ file: File) async throws -> Patch? {
        let filePath = file.getExtractedFilePath().lowercased()
        for parser in patchParsers {
            if parser.extensions.contains(where: { filePath.hasSuffix($0) }) {
                return try await parser.factory(file)
            }
        }
        return nil
    }

    public static func patchFromFileContents(_ file: File) async throws -> Patch? {
        let fileHeader = try await file.createReadStream { readable in
            try await readHeaderHex(readable, length: maxHeaderLengthBytes)
        }

        for parser in patchParsers {
            if parser.fileSignatures.contains(where: { sig in
                fileHeader.hasPrefix(sig.map { String(format: "%02x", $0) }.joined())
            }) {
                return try await parser.factory(file)
            }
        }
        return nil
    }

    private static func readHeaderHex(_ readable: FileHandle, length: Int) async throws -> String {
        let data = try readable.readToEnd() ?? Data()
        return data.prefix(length).map { String(format: "%02x", $0) }.joined()
    }
}
