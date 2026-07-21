import Foundation

/// Prevents circular dependencies between Patch and its concrete types.
public enum PatchFactory {
    private struct PatchParser {
        let extensions: [String]
        let fileSignatures: [Data]
        let factory: (File) async throws -> Patch
    }

    private static let patchParsers: [PatchParser] = [
        PatchParser(extensions: APSPatch.supportedExtensions, fileSignatures: [APSPatch.fileSignature], factory: APSPatch.patchFrom),
        PatchParser(extensions: BPSPatch.supportedExtensions, fileSignatures: [BPSPatch.fileSignature], factory: BPSPatch.patchFrom),
        PatchParser(extensions: DPSPatch.supportedExtensions, fileSignatures: [], factory: DPSPatch.patchFrom),
        PatchParser(extensions: IPSPatch.supportedExtensions, fileSignatures: IPSPatch.fileSignatures, factory: IPSPatch.patchFrom),
        PatchParser(extensions: NinjaPatch.supportedExtensions, fileSignatures: [NinjaPatch.fileSignature], factory: NinjaPatch.patchFrom),
        PatchParser(extensions: PPFPatch.supportedExtensions, fileSignatures: [PPFPatch.fileSignature], factory: PPFPatch.patchFrom),
        PatchParser(extensions: UPSPatch.supportedExtensions, fileSignatures: [UPSPatch.fileSignature], factory: UPSPatch.patchFrom),
        PatchParser(extensions: VcdiffPatch.supportedExtensions, fileSignatures: [VcdiffPatch.fileSignature], factory: VcdiffPatch.patchFrom),
    ]

    private static let maxHeaderLengthBytes: Int = patchParsers
        .flatMap(\.fileSignatures)
        .map(\.count)
        .max() ?? 0

    public static func getSupportedExtensions() -> [String] {
        ArrayUtil.unique(patchParsers.flatMap(\.extensions)).sorted()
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

    private static func readHeaderHex(_ readable: AsyncStream<Data>, length: Int) async throws -> String {
        var chunks: [Data] = []
        var readBytes = 0
        for await chunk in readable {
            if chunk.isEmpty { continue }
            chunks.append(chunk)
            readBytes += chunk.count
            if readBytes >= length { break }
        }
        let combined = chunks.reduce(into: Data()) { $0.append($1) }
        return combined.prefix(length).map { String(format: "%02x", $0) }.joined()
    }
}
