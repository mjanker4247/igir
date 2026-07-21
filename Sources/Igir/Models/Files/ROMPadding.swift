import Foundation

public struct ROMPaddingProps: Codable, Sendable {
    public var paddedSize: Int
    public var fillByte: Int
    public var crc32: String?
    public var md5: String?
    public var sha1: String?
    public var sha256: String?

    enum CodingKeys: String, CodingKey {
        case paddedSize, fillByte, crc32, md5, sha1, sha256
    }

    public init(
        paddedSize: Int = 0,
        fillByte: Int = 0x00,
        crc32: String? = nil,
        md5: String? = nil,
        sha1: String? = nil,
        sha256: String? = nil
    ) {
        self.paddedSize = paddedSize
        self.fillByte = fillByte
        self.crc32 = crc32
        self.md5 = md5
        self.sha1 = sha1
        self.sha256 = sha256
    }
}

/// Trailing padding metadata for trimmed ROM files.
public struct ROMPadding: Codable, Sendable, ChecksumProps {
    private static let possibleFillBytes: [UInt8] = [0x00, 0xff]

    public let paddedSize: Int
    public let fillByte: Int
    public let crc32: String?
    public let md5: String?
    public let sha1: String?
    public let sha256: String?

    public init(_ props: ROMPaddingProps = ROMPaddingProps(paddedSize: 0, fillByte: 0x00)) {
        self.paddedSize = props.paddedSize
        self.fillByte = props.fillByte
        self.crc32 = props.crc32
        self.md5 = props.md5
        self.sha1 = props.sha1
        self.sha256 = props.sha256
    }

    public static func getKnownFillBytesCount() -> Int { possibleFillBytes.count }

    public static func fileOfObject(_ obj: ROMPaddingProps) -> ROMPadding { ROMPadding(obj) }

    public func toROMPaddingProps() -> ROMPaddingProps {
        ROMPaddingProps(paddedSize: paddedSize, fillByte: fillByte, crc32: crc32, md5: md5, sha1: sha1, sha256: sha256)
    }

    public func getPaddedSize() -> Int { paddedSize }
    public func getFillByte() -> Int { fillByte }
    public func getCrc32() -> String? { crc32 }
    public func getMd5() -> String? { md5 }
    public func getSha1() -> String? { sha1 }
    public func getSha256() -> String? { sha256 }

    public static func paddingsFromFile(_ file: File, callback: FsReadCallback? = nil) async throws -> [ROMPadding] {
        let paddedSize = Int(pow(2.0, ceil(log2(Double(max(file.getSize(), 1))))))
        if paddedSize == file.getSize() { return [] }
        callback?(0, paddedSize)
        throw IgirException("not yet implemented")
    }
}
