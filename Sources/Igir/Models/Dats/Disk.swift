import Foundation

public struct DiskProps: Sendable {
    public var name: String
    public var size: Int?
    public var crc32: String?
    public var md5: String?
    public var sha1: String?
    public var sha256: String?
    public var status: ROMStatus?
    public var merge: String?
    public var bios: String?

    public init(
        name: String = "",
        size: Int? = nil,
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
        self.crc32 = crc32
        self.md5 = md5
        self.sha1 = sha1
        self.sha256 = sha256
        self.status = status
        self.merge = merge
        self.bios = bios
    }
}

public final class Disk: ROM, @unchecked Sendable {
    public init(_ props: DiskProps = DiskProps()) {
        super.init(ROMProps(
            name: props.name,
            size: props.size ?? 0,
            crc32: props.crc32,
            md5: props.md5,
            sha1: props.sha1,
            sha256: props.sha256,
            status: props.status,
            merge: props.merge,
            bios: props.bios
        ))
    }

    public override func withName(_ name: String) -> ROM {
        guard name != self.name else { return self }
        return Disk(DiskProps(name: name, size: size, crc32: crc32, md5: md5, sha1: sha1, sha256: sha256, status: status, merge: merge, bios: bios))
    }

    public required init(from decoder: Decoder) throws {
        try super.init(from: decoder)
    }
}

