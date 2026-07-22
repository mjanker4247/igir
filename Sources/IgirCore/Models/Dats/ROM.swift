import Foundation

public enum ROMStatus: String, Codable, Sendable {
    case baddump, nodump, good
}

public struct ROMProps: ChecksumProps, Sendable {
    public var name: String
    public var size: Int
    public var crc32: String?
    public var md5: String?
    public var sha1: String?
    public var sha256: String?
    public var status: ROMStatus?
    public var merge: String?
    public var bios: String?

    public init(
        name: String = "",
        size: Int = 0,
        crc32: String? = nil,
        md5: String? = nil,
        sha1: String? = nil,
        sha256: String? = nil,
        status: ROMStatus? = nil,
        merge: String? = nil,
        bios: String? = nil
    ) {
        self.name = name
        self.size = size
        self.crc32 = crc32.map { ChecksumValues.normalize($0, width: 8) }
        self.md5 = md5.map { ChecksumValues.normalize($0, width: 32) }
        self.sha1 = sha1.map { ChecksumValues.normalize($0, width: 40) }
        self.sha256 = sha256.map { ChecksumValues.normalize($0, width: 64) }
        self.status = status
        self.merge = merge
        self.bios = bios
    }
}

open class ROM: Codable, @unchecked Sendable {
    public let name: String
    public let size: Int
    public let crc32: String?
    public let md5: String?
    public let sha1: String?
    public let sha256: String?
    public let status: ROMStatus?
    public let merge: String?
    public let bios: String?

    enum CodingKeys: String, CodingKey {
        case name, size, md5, sha1, sha256, status, merge, bios
        case crc32 = "crc"
    }

    public init(_ props: ROMProps = ROMProps()) {
        self.name = props.name
        self.size = props.size
        self.crc32 = props.crc32
        self.md5 = props.md5
        self.sha1 = props.sha1
        self.sha256 = props.sha256
        self.status = props.status
        self.merge = props.merge
        self.bios = props.bios
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        if let intSize = try container.decodeIfPresent(Int.self, forKey: .size) {
            size = intSize
        } else if let stringSize = try container.decodeIfPresent(String.self, forKey: .size),
                  let parsed = Int(stringSize) {
            size = parsed
        } else {
            size = 0
        }
        crc32 = (try container.decodeIfPresent(String.self, forKey: .crc32))
            .map { ChecksumValues.normalize($0, width: 8) }
        md5 = (try container.decodeIfPresent(String.self, forKey: .md5))
            .map { ChecksumValues.normalize($0, width: 32) }
        sha1 = (try container.decodeIfPresent(String.self, forKey: .sha1))
            .map { ChecksumValues.normalize($0, width: 40) }
        sha256 = (try container.decodeIfPresent(String.self, forKey: .sha256))
            .map { ChecksumValues.normalize($0, width: 64) }
        status = try container.decodeIfPresent(ROMStatus.self, forKey: .status)
        merge = try container.decodeIfPresent(String.self, forKey: .merge)
        bios = try container.decodeIfPresent(String.self, forKey: .bios)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(size, forKey: .size)
        try container.encodeIfPresent(crc32, forKey: .crc32)
        try container.encodeIfPresent(md5, forKey: .md5)
        try container.encodeIfPresent(sha1, forKey: .sha1)
        try container.encodeIfPresent(sha256, forKey: .sha256)
        try container.encodeIfPresent(status, forKey: .status)
        try container.encodeIfPresent(merge, forKey: .merge)
        try container.encodeIfPresent(bios, forKey: .bios)
    }

    public func toXmlDatObj() -> [String: Any] {
        var attrs: [String: Any] = ["name": getName(), "size": getSize()]
        if let crc32 { attrs["crc"] = crc32 }
        if let md5 { attrs["md5"] = md5 }
        if let sha1 { attrs["sha1"] = sha1 }
        if let sha256 { attrs["sha256"] = sha256 }
        if let status { attrs["status"] = status.rawValue }
        return ["$": attrs]
    }

    public func getName() -> String { name.replacingOccurrences(of: "\\", with: "/") }
    public func getSize() -> Int { size }
    public func getCrc32() -> String? { crc32 }
    public func getMd5() -> String? { md5 }
    public func getSha1() -> String? { sha1 }
    public func getSha256() -> String? { sha256 }
    public func getStatus() -> ROMStatus? { status }
    public func getMerge() -> String? { merge }
    public func getBios() -> String? { bios }

    open func withName(_ name: String) -> ROM {
        guard name != self.name else { return self }
        return ROM(ROMProps(name: name, size: size, crc32: crc32, md5: md5, sha1: sha1, sha256: sha256, status: status, merge: merge, bios: bios))
    }

    public func toFile() async throws -> File {
        try await File.fileOf(FileProps(filePath: getName(), size: getSize(), crc32: crc32, md5: md5, sha1: sha1, sha256: sha256))
    }

    public func toArchiveEntry<A: Archive>(_ archive: A) async throws -> ArchiveEntry<A> {
        try await ArchiveEntry.entryOf(ArchiveEntryProps(archive: archive, entryPath: getName(), size: getSize(), crc32: crc32, md5: md5, sha1: sha1, sha256: sha256))
    }

    public func hashCode() -> String {
        sha256 ?? sha1 ?? md5 ?? "\(getCrc32() ?? "")|\(getSize())"
    }
}

