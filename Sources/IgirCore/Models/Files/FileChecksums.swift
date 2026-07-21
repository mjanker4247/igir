import Foundation

public struct ChecksumBitmask: OptionSet, Codable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let none = ChecksumBitmask([])
    public static let crc32 = ChecksumBitmask(rawValue: 0x001)
    public static let md5 = ChecksumBitmask(rawValue: 0x010)
    public static let sha1 = ChecksumBitmask(rawValue: 0x100)
    public static let sha256 = ChecksumBitmask(rawValue: 0x1000)

    public static let all: [ChecksumBitmask] = [.crc32, .md5, .sha1, .sha256]
}

extension ChecksumBitmask {
    public var name: String? {
        ChecksumBitmaskName.allCases.first { $0 != .none && intersection($0.value) == $0.value }?.rawValue
    }
}

public enum ChecksumBitmaskName: String, CaseIterable, Sendable {
    case none = "NONE"
    case crc32 = "CRC32"
    case md5 = "MD5"
    case sha1 = "SHA1"
    case sha256 = "SHA256"

    public var value: ChecksumBitmask {
        switch self {
        case .none: .none
        case .crc32: .crc32
        case .md5: .md5
        case .sha1: .sha1
        case .sha256: .sha256
        }
    }

    public static func from(name: String) -> ChecksumBitmask? {
        guard let match = allCases.first(where: { $0.rawValue.uppercased() == name.uppercased() }) else {
            return nil
        }
        return match == .none ? nil : match.value
    }
}

public protocol ChecksumProps: Sendable {
    var crc32: String? { get }
    var md5: String? { get }
    var sha1: String? { get }
    var sha256: String? { get }
}

public struct ChecksumValues: ChecksumProps, Codable, Equatable, Sendable {
    public var crc32: String?
    public var md5: String?
    public var sha1: String?
    public var sha256: String?
    public var size: Int?

    public init(
        crc32: String? = nil,
        md5: String? = nil,
        sha1: String? = nil,
        sha256: String? = nil,
        size: Int? = nil
    ) {
        self.crc32 = crc32.map { ChecksumValues.normalize($0, width: 8) }
        self.md5 = md5.map { ChecksumValues.normalize($0, width: 32) }
        self.sha1 = sha1.map { ChecksumValues.normalize($0, width: 40) }
        self.sha256 = sha256.map { ChecksumValues.normalize($0, width: 64) }
        self.size = size
    }

    public static func normalize(_ value: String, width: Int) -> String {
        let stripped = value.lowercased().replacingOccurrences(of: "^0x", with: "", options: .regularExpression)
        let filtered = stripped.filter { $0.isHexDigit }
        return String(repeating: "0", count: max(0, width - filtered.count)) + filtered
    }

    public static func checksumBitmaskString(_ bitmask: ChecksumBitmask) -> String {
        ChecksumBitmaskName.allCases
            .filter { $0 != .none && !bitmask.intersection($0.value).isEmpty }
            .map(\.rawValue)
            .joined(separator: ", ")
    }
}

/// Checksum hashing delegated to `FileChecksumsService`.
public enum FileChecksums {
    public typealias ReadCallback = @Sendable (_ progress: Int, _ total: Int?) -> Void

    public static func hashData(_ data: Data, checksumBitmask: ChecksumBitmask) async throws -> ChecksumValues {
        try await FileChecksumsService.shared.hashData(data, checksumBitmask: checksumBitmask)
    }

    public static func hashFile(
        _ filePath: String,
        checksumBitmask: ChecksumBitmask,
        start: Int? = nil,
        end: Int? = nil,
        callback: ReadCallback? = nil
    ) async throws -> ChecksumValues {
        try await FileChecksumsService.shared.hashFile(
            filePath,
            checksumBitmask: checksumBitmask,
            start: start,
            end: end,
            callback: callback
        )
    }
}
