import Foundation

/// Singleton zero-byte file with precomputed checksums.
public final class ZeroSizeFile: File, @unchecked Sendable {
    private static let shared = ZeroSizeFile()

    public static func getInstance() -> ZeroSizeFile { shared }

    private init() {
        super.init(FileProps(
            filePath: "/dev/null",
            size: 0,
            crc32: "00000000",
            crc32WithoutHeader: "00000000",
            md5: "d41d8cd98f00b204e9800998ecf8427e",
            md5WithoutHeader: "d41d8cd98f00b204e9800998ecf8427e",
            sha1: "da39a3ee5e6b4b0d3255bfef95601890afd80709",
            sha1WithoutHeader: "da39a3ee5e6b4b0d3255bfef95601890afd80709",
            sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            sha256WithoutHeader: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        ))
    }

    public override func extractToFile(_ destinationPath: String, callback: FsReadCallback? = nil) async throws {
        if await FsUtil.exists(destinationPath) {
            try await FsUtil.rm(destinationPath, force: true)
        }
        try await FsUtil.touch(destinationPath)
    }

    public override func withProps(_ props: FileProps) -> File { self }

    public override func withFileHeader(_ fileHeader: ROMHeader) async throws -> File {
        throw IgirException("\(type(of: self)) can't have a header")
    }

    public override func withoutFileHeader() -> File {
        throw IgirException("\(type(of: self)) can't have a header")
    }

    public override func withPaddings(_ paddings: [ROMPadding]) -> File {
        throw IgirException("\(type(of: self)) can't be padded")
    }

    public override func withPatch(_ patch: Patch) -> File {
        throw IgirException("\(type(of: self)) can't be patched")
    }
}
