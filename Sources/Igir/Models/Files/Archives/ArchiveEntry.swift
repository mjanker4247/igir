import Foundation

public struct ArchiveEntryProps<A: Archive>: Sendable {
    public var archive: A
    public var entryPath: String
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
        archive: A,
        entryPath: String,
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
        self.archive = archive
        self.entryPath = entryPath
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

public final class ArchiveEntry<A: Archive>: File, ArchiveEntryProtocol, @unchecked Sendable {
    public let archive: A
    public let entryPath: String

    private init(_ props: ArchiveEntryProps<A>) {
        self.archive = props.archive
        self.entryPath = props.entryPath.replacingOccurrences(of: "\\", with: "/")
        super.init(FileProps(
            filePath: props.archive.getFilePath(),
            size: props.size,
            checksumBitmask: props.checksumBitmask,
            crc32: props.crc32,
            crc32WithoutHeader: props.crc32WithoutHeader,
            md5: props.md5,
            md5WithoutHeader: props.md5WithoutHeader,
            sha1: props.sha1,
            sha1WithoutHeader: props.sha1WithoutHeader,
            sha256: props.sha256,
            sha256WithoutHeader: props.sha256WithoutHeader,
            symlinkSource: props.symlinkSource,
            fileHeader: props.fileHeader,
            paddings: props.paddings,
            patch: props.patch,
            canBeCandidateInput: props.canBeCandidateInput
        ))
    }

    public static func entryOf(_ props: ArchiveEntryProps<A>, checksumBitmask: ChecksumBitmask = .none) async throws -> ArchiveEntry<A> {
        ArchiveEntry(ArchiveEntryProps(
            archive: props.archive,
            entryPath: props.entryPath,
            size: props.size,
            checksumBitmask: checksumBitmask == .none ? props.checksumBitmask : checksumBitmask,
            crc32: props.crc32,
            crc32WithoutHeader: props.crc32WithoutHeader,
            md5: props.md5,
            md5WithoutHeader: props.md5WithoutHeader,
            sha1: props.sha1,
            sha1WithoutHeader: props.sha1WithoutHeader,
            sha256: props.sha256,
            sha256WithoutHeader: props.sha256WithoutHeader,
            symlinkSource: props.symlinkSource,
            fileHeader: props.fileHeader,
            paddings: props.paddings,
            patch: props.patch,
            canBeCandidateInput: props.canBeCandidateInput
        ))
    }

    public func getArchive() -> any Archive { archive }
    public func canExtract() -> Bool { archive.canExtract(self) }

    public override func getExtractedFilePath() -> String {
        entryPath.split(separator: "|", maxSplits: 1).first.map(String.init) ?? entryPath
    }

    public func getEntryPath() -> String { entryPath }

    public override func extractToFile(_ extractedFilePath: String, callback: FsReadCallback? = nil) async throws {
        try await archive.extractEntryToFile(entryPath: entryPath, extractedFilePath: extractedFilePath, callback: callback)
    }

    public override func withFilePath(_ filePath: String) -> File {
        guard archive.getFilePath() != filePath else { return self }
        return ArchiveEntry(ArchiveEntryProps(archive: archive.withFilePath(filePath), entryPath: entryPath))
    }

    public func withEntryPath(_ entryPath: String) -> ArchiveEntry<A> {
        guard entryPath != self.entryPath else { return self }
        return ArchiveEntry(ArchiveEntryProps(archive: archive, entryPath: entryPath))
    }

    public func withProps(_ props: ArchiveEntryProps<A>) -> ArchiveEntry<A> {
        ArchiveEntry(props)
    }

    public override func toString() -> String {
        if let src = getSymlinkSource() {
            return "\(getFilePath())|\(getExtractedFilePath()) -> \(src)|\(getExtractedFilePath())"
        }
        return "\(getFilePath())|\(getExtractedFilePath())"
    }

    public override func equals(_ other: File) -> Bool {
        guard super.equals(other), let other = other as? ArchiveEntry<A> else { return false }
        return getEntryPath() == other.getEntryPath()
    }

    public func toEntryProps() -> [String: String] {
        var props = toFileProps()
        props["entryPath"] = entryPath
        return props
    }

    public static func entryOfObject(archive: A, props: [String: String]) async throws -> ArchiveEntry<A> {
        try await entryOf(ArchiveEntryProps(
            archive: archive,
            entryPath: props["entryPath"] ?? "",
            size: props["size"].flatMap(Int.init),
            crc32: props["crc32"],
            md5: props["md5"],
            sha1: props["sha1"],
            sha256: props["sha256"]
        ))
    }
}

