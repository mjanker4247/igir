import Foundation

/// Filename normalization and ordering rules for TorrentZip / RVZSTD.
public enum TorrentZipPath {
    /// Forward-slash paths only; required before sorting.
    public static func normalize(_ filename: String) -> String {
        filename.replacingOccurrences(of: "\\", with: "/")
    }

    /// Case-insensitive, locale-independent ordering on the normalized path.
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = normalize(lhs).lowercased()
        let b = normalize(rhs).lowercased()
        if a < b { return .orderedAscending }
        if a > b { return .orderedDescending }
        return .orderedSame
    }

    public static func lessThan(_ lhs: String, _ rhs: String) -> Bool {
        compare(lhs, rhs) == .orderedAscending
    }

    /// Drop directory entries whose existence is implied by a nested file.
    public static func omittingImpliedDirectories<S: Sequence>(
        _ filenames: S
    ) -> [String] where S.Element == String {
        let normalized = filenames.map(normalize)
        return normalized.filter { name in
            guard name.hasSuffix("/") else { return true }
            return !normalized.contains { other in
                other != name && other.hasPrefix(name)
            }
        }
    }

    public static func sortedTorrentZipOrder<S: Sequence>(
        _ filenames: S
    ) -> [String] where S.Element == String {
        omittingImpliedDirectories(filenames).sorted(by: lessThan)
    }
}
