import Foundation

/// Deterministic zip profile written by Igir.
public enum TorrentZipFormat: String, Sendable, CaseIterable {
    case torrentZip = "TORRENTZIP"
    case rvzstd = "RVZSTD"

    public var compressionMethod: TorrentZipCompressionMethod {
        switch self {
        case .torrentZip: .deflate
        case .rvzstd: .zstd
        }
    }

    /// DOS last-mod time baked into every local/central header.
    public var fileModificationTime: UInt16 {
        switch self {
        case .torrentZip: 48_128 // 23:32:00
        case .rvzstd: 0
        }
    }

    /// DOS last-mod date baked into every local/central header.
    public var fileModificationDate: UInt16 {
        switch self {
        case .torrentZip: 8_600 // 1996-12-24
        case .rvzstd: 0
        }
    }

    public var commentPrefix: String {
        switch self {
        case .torrentZip: "TORRENTZIPPED-"
        case .rvzstd: "RVZSTD-"
        }
    }

    public var commentLength: Int {
        switch self {
        case .torrentZip: 22
        case .rvzstd: 15
        }
    }

    public func archiveComment(centralDirectoryCRC32: UInt32) -> String {
        "\(commentPrefix)\(String(format: "%08X", centralDirectoryCRC32))"
    }
}

public enum TorrentZipCompressionMethod: String, Sendable {
    case deflate = "DEFLATE"
    case zstd = "ZSTD"
}
