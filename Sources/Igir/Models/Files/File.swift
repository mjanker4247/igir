import Foundation

public struct FileProps: Sendable {
    public var filePath: String
    public var size: Int?
    public var checksumBitmask: ChecksumBitmask?
    public var crc32: String?
    public var crc32WithoutHeader: String?
    public var md5: String?
    public var md5WithoutHeader: String?
    public var sha1: String?
    public var sha1WithoutHeader: String?
    public var sha256: String?
    public var sha256WithoutHeader: String?
    public var symlinkSource: String?
    public var fileHeader: ROMHeader?
    public var paddings: [ROMPadding]?
    public var patch: Patch?
    public var canBeCandidateInput: Bool?

    public init(
        filePath: String,
        size: Int? = nil,
        checksumBitmask: ChecksumBitmask? = nil,
        crc32: String? = nil,
        crc32WithoutHeader: String? = nil,
        md5: String? = nil,
        md5WithoutHeader: String? = nil,
        sha1: String? = nil,
        sha1WithoutHeader: String? = nil,
        sha256: String? = nil,
        sha256WithoutHeader: String? = nil,
        symlinkSource: String? = nil,
        fileHeader: ROMHeader? = nil,
        paddings: [ROMPadding]? = nil,
        patch: Patch? = nil,
        canBeCandidateInput: Bool? = nil
    ) {
        self.filePath = filePath
        self.size = size
        self.checksumBitmask = checksumBitmask
        self.crc32 = crc32
        self.crc32WithoutHeader = crc32WithoutHeader
        self.md5 = md5
        self.md5WithoutHeader = md5WithoutHeader
        self.sha1 = sha1
        self.sha1WithoutHeader = sha1WithoutHeader
        self.sha256 = sha256
        self.sha256WithoutHeader = sha256WithoutHeader
        self.symlinkSource = symlinkSource
        self.fileHeader = fileHeader
        self.paddings = paddings
        self.patch = patch
        self.canBeCandidateInput = canBeCandidateInput
    }
}

/// A file on disk or at a URL with checksum and metadata.
open class File: @unchecked Sendable {
    public let filePath: String
    public let size: Int
    public let checksumBitmask: ChecksumBitmask?
    public let crc32: String?
    public let crc32WithoutHeader: String?
    public let md5: String?
    public let md5WithoutHeader: String?
    public let sha1: String?
    public let sha1WithoutHeader: String?
    public let sha256: String?
    public let sha256WithoutHeader: String?
    public let isUrl: Bool
    public let symlinkSource: String?
    public let fileHeader: ROMHeader?
    public let paddings: [ROMPadding]
    public let patch: Patch?
    public let canBeCandidateInput: Bool?

    init(_ props: FileProps) {
        let isUrl = UrlUtil.canParse(props.filePath)
        self.isUrl = isUrl
        self.filePath = isUrl ? props.filePath : (props.filePath as NSString).standardizingPath
        self.size = props.size ?? 0
        self.checksumBitmask = props.checksumBitmask
        self.crc32 = props.crc32.map { ChecksumValues.normalize($0, width: 8) }
        self.crc32WithoutHeader = props.crc32WithoutHeader.map { ChecksumValues.normalize($0, width: 8) }
        self.md5 = props.md5.map { ChecksumValues.normalize($0, width: 32) }
        self.md5WithoutHeader = props.md5WithoutHeader.map { ChecksumValues.normalize($0, width: 32) }
        self.sha1 = props.sha1.map { ChecksumValues.normalize($0, width: 40) }
        self.sha1WithoutHeader = props.sha1WithoutHeader.map { ChecksumValues.normalize($0, width: 40) }
        self.sha256 = props.sha256.map { ChecksumValues.normalize($0, width: 64) }
        self.sha256WithoutHeader = props.sha256WithoutHeader.map { ChecksumValues.normalize($0, width: 64) }
        self.symlinkSource = props.symlinkSource
        self.fileHeader = props.fileHeader
        self.paddings = props.paddings ?? []
        self.patch = props.patch
        self.canBeCandidateInput = props.canBeCandidateInput
    }

    public static func fileOf(_ props: FileProps, checksumBitmask: ChecksumBitmask = .none) async throws -> File {
        var finalSize = props.size
        var finalCrc = props.crc32
        var finalCrcNoHeader = props.fileHeader != nil ? props.crc32WithoutHeader : props.crc32
        var finalMd5 = props.md5
        var finalMd5NoHeader = props.fileHeader != nil ? props.md5WithoutHeader : props.md5
        var finalSha1 = props.sha1
        var finalSha1NoHeader = props.fileHeader != nil ? props.sha1WithoutHeader : props.sha1
        var finalSha256 = props.sha256
        var finalSha256NoHeader = props.fileHeader != nil ? props.sha256WithoutHeader : props.sha256
        var finalSymlink = props.symlinkSource

        if await FsUtil.exists(props.filePath) {
            if finalSize == nil {
                finalSize = Int(await FsUtil.size(props.filePath))
            }
            let needsHash = (!finalCrc.isNilOrEmpty == false && checksumBitmask.contains(.crc32)) ||
                (finalMd5 == nil && checksumBitmask.contains(.md5)) ||
                (finalSha1 == nil && checksumBitmask.contains(.sha1)) ||
                (finalSha256 == nil && checksumBitmask.contains(.sha256))
            if needsHash {
                let h = try await FileChecksums.hashFile(props.filePath, checksumBitmask: checksumBitmask)
                finalCrc = h.crc32 ?? finalCrc
                finalMd5 = h.md5 ?? finalMd5
                finalSha1 = h.sha1 ?? finalSha1
                finalSha256 = h.sha256 ?? finalSha256
            }
            if let header = props.fileHeader, checksumBitmask != .none {
                let h = try await FileChecksums.hashFile(
                    props.filePath, checksumBitmask: checksumBitmask,
                    start: header.getDataOffsetBytes()
                )
                finalCrcNoHeader = h.crc32
                finalMd5NoHeader = h.md5
                finalSha1NoHeader = h.sha1
                finalSha256NoHeader = h.sha256
            }
            if await FsUtil.isSymlink(props.filePath) {
                finalSymlink = try await FsUtil.readlink(props.filePath)
            }
        } else {
            finalSize = finalSize ?? 0
        }

        return File(FileProps(
            filePath: props.filePath,
            size: finalSize,
            checksumBitmask: checksumBitmask == .none ? nil : checksumBitmask,
            crc32: finalCrc,
            crc32WithoutHeader: finalCrcNoHeader ?? finalCrc,
            md5: finalMd5,
            md5WithoutHeader: finalMd5NoHeader ?? finalMd5,
            sha1: finalSha1,
            sha1WithoutHeader: finalSha1NoHeader ?? finalSha1,
            sha256: finalSha256,
            sha256WithoutHeader: finalSha256NoHeader ?? finalSha256,
            symlinkSource: finalSymlink,
            fileHeader: props.fileHeader,
            paddings: props.paddings,
            patch: props.patch,
            canBeCandidateInput: props.canBeCandidateInput
        ))
    }

    public func getFilePath() -> String { filePath }
    public func getSize() -> Int { size }
    public func getSizeWithoutHeader() -> Int { size - (fileHeader?.getDataOffsetBytes() ?? 0) }
    public func getExtractedFilePath() -> String { (filePath as NSString).lastPathComponent }
    public func getCrc32() -> String? { crc32 }
    public func getCrc32WithoutHeader() -> String? { crc32WithoutHeader }
    public func getMd5() -> String? { md5 }
    public func getMd5WithoutHeader() -> String? { md5WithoutHeader }
    public func getSha1() -> String? { sha1 }
    public func getSha1WithoutHeader() -> String? { sha1WithoutHeader }
    public func getSha256() -> String? { sha256 }
    public func getSha256WithoutHeader() -> String? { sha256WithoutHeader }
    public func getSymlinkSource() -> String? { symlinkSource }
    public func getFileHeader() -> ROMHeader? { fileHeader }
    public func getPaddings() -> [ROMPadding] { paddings }
    public func getPatch() -> Patch? { patch }
    public func isURL() -> Bool { isUrl }
    public func getCanBeCandidateInput() -> Bool { canBeCandidateInput ?? true }

    public func getChecksumBitmask() -> ChecksumBitmask {
        checksumBitmask ?? [
            crc32 != nil ? ChecksumBitmask.crc32 : [],
            md5 != nil ? ChecksumBitmask.md5 : [],
            sha1 != nil ? ChecksumBitmask.sha1 : [],
            sha256 != nil ? ChecksumBitmask.sha256 : [],
        ].reduce(into: ChecksumBitmask()) { $0.formUnion($1) }
    }

    open func extractToFile(_ destinationPath: String, callback: FsReadCallback? = nil) async throws {
        try await FsUtil.copyFile(src: filePath, dest: destinationPath, callback: callback)
    }

    open func extractToTempFile<T>(_ callback: @escaping @Sendable (String) async throws -> T) async throws -> T {
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent(getExtractedFilePath()))
        let tempDir = (tempFile as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(tempDir)) {
            try await FsUtil.mkdir(tempDir, recursive: true)
        }
        try await extractToFile(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        return try await callback(tempFile)
    }

    open func extractToTempIOFile<T>(
        _ flags: String,
        _ callback: @escaping @Sendable (IOFile) async throws -> T
    ) async throws -> T {
        try await extractToTempFile { tempFile in
            let io = try await IOFile.fileFrom(tempFile, mode: flags)
            defer { Task { try? await io.close() } }
            return try await callback(io)
        }
    }

    open func extractAndTransformToFile(_ destinationPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }

    open func createReadStream<T>(
        _ callback: @escaping @Sendable (FileHandle) async throws -> T,
        start: Int = 0
    ) async throws -> T {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: filePath))
        defer { try? handle.close() }
        if start > 0 { try handle.seek(toOffset: UInt64(start)) }
        return try await callback(handle)
    }

    open func createTransformedReadStream<T>(
        _ callback: @escaping @Sendable (FileHandle) async throws -> T
    ) async throws -> T {
        throw IgirException("not yet implemented")
    }

    open func withProps(_ props: FileProps) -> File { File(props) }

    open func withFilePath(_ filePath: String) -> File {
        guard filePath != self.filePath else { return self }
        return File(FileProps(
            filePath: filePath, size: size, checksumBitmask: checksumBitmask,
            crc32: crc32, crc32WithoutHeader: crc32WithoutHeader,
            md5: md5, md5WithoutHeader: md5WithoutHeader,
            sha1: sha1, sha1WithoutHeader: sha1WithoutHeader,
            sha256: sha256, sha256WithoutHeader: sha256WithoutHeader,
            symlinkSource: symlinkSource, fileHeader: fileHeader,
            paddings: paddings, patch: patch, canBeCandidateInput: canBeCandidateInput
        ))
    }

    open func withFileHeader(_ fileHeader: ROMHeader) async throws -> File {
        guard self.fileHeader !== fileHeader else { return self }
        return try await File.fileOf(FileProps(
            filePath: filePath, size: size, fileHeader: fileHeader,
            paddings: [], patch: nil
        ), checksumBitmask: getChecksumBitmask())
    }

    open func withoutFileHeader() -> File {
        guard fileHeader != nil else { return self }
        return File(FileProps(
            filePath: filePath, size: size, checksumBitmask: checksumBitmask,
            crc32: crc32, crc32WithoutHeader: crc32,
            md5: md5, md5WithoutHeader: md5,
            sha1: sha1, sha1WithoutHeader: sha1,
            sha256: sha256, sha256WithoutHeader: sha256,
            symlinkSource: symlinkSource, paddings: paddings, patch: patch,
            canBeCandidateInput: canBeCandidateInput
        ))
    }

    open func withPaddings(_ paddings: [ROMPadding]) -> File {
        File(FileProps(
            filePath: filePath, size: size, checksumBitmask: checksumBitmask,
            crc32: crc32, crc32WithoutHeader: crc32WithoutHeader,
            md5: md5, md5WithoutHeader: md5WithoutHeader,
            sha1: sha1, sha1WithoutHeader: sha1WithoutHeader,
            sha256: sha256, sha256WithoutHeader: sha256WithoutHeader,
            symlinkSource: symlinkSource,
            fileHeader: paddings.isEmpty ? fileHeader : nil,
            paddings: paddings,
            patch: paddings.isEmpty ? patch : nil,
            canBeCandidateInput: canBeCandidateInput
        ))
    }

    open func withPatch(_ patch: Patch) -> File {
        guard patch.getCrcBefore() == getCrc32() else { return self }
        return File(FileProps(
            filePath: filePath, size: size, checksumBitmask: checksumBitmask,
            crc32: crc32, crc32WithoutHeader: crc32WithoutHeader,
            md5: md5, md5WithoutHeader: md5WithoutHeader,
            sha1: sha1, sha1WithoutHeader: sha1WithoutHeader,
            sha256: sha256, sha256WithoutHeader: sha256WithoutHeader,
            symlinkSource: symlinkSource, paddings: [], patch: patch,
            canBeCandidateInput: canBeCandidateInput
        ))
    }

    open func toString() -> String {
        if let src = symlinkSource {
            return "\(filePath)|\(getExtractedFilePath()) -> \(src)|\(getExtractedFilePath())"
        }
        return "\(filePath)|\(getExtractedFilePath())"
    }

    open func hashCode() -> String {
        sha256 ?? sha1 ?? md5 ?? "\(crc32 ?? "")|\(size)"
    }

    open func equals(_ other: File) -> Bool {
        filePath == other.filePath && size == other.size && crc32 == other.crc32
    }

    public func toFileProps() -> [String: String] {
        var props: [String: String] = ["size": String(size)]
        if let crc32 { props["crc32"] = crc32 }
        if let md5 { props["md5"] = md5 }
        if let sha1 { props["sha1"] = sha1 }
        if let sha256 { props["sha256"] = sha256 }
        return props
    }

    public static func fileOfObject(filePath: String, props: [String: String]) async throws -> File {
        try await fileOf(FileProps(
            filePath: filePath,
            size: props["size"].flatMap(Int.init),
            crc32: props["crc32"],
            md5: props["md5"],
            sha1: props["sha1"],
            sha256: props["sha256"]
        ))
    }
}

private extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool { self?.isEmpty ?? true }
}

extension File: ChecksumProps {}
