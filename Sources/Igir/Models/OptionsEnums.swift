import Foundation

public enum InputChecksumArchivesMode: Int, Codable, Sendable, CaseIterable {
    case never = 1, auto = 2, always = 3
    public static func from(string: String?) -> InputChecksumArchivesMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum LinkMode: Int, Codable, Sendable, CaseIterable {
    case hardlink = 1, symlink = 2, reflink = 3
    public static func from(string: String?) -> LinkMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).uppercased() == s.uppercased() }
    }
}

public enum MergeMode: Int, Codable, Sendable, CaseIterable {
    case fullNonMerged = 1, nonMerged = 2, split = 3, merged = 4
    public static func from(string: String?) -> MergeMode? {
        guard let s = string?.lowercased() else { return nil }
        let map: [String: MergeMode] = [
            "fullnonmerged": .fullNonMerged, "nonmerged": .nonMerged,
            "split": .split, "merged": .merged,
        ]
        return map[s]
    }
}

public enum GameSubdirMode: Int, Codable, Sendable, CaseIterable {
    case never = 1, multiple = 2, always = 3
    public static func from(string: String?) -> GameSubdirMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum FixExtensionMode: Int, Codable, Sendable, CaseIterable {
    case never = 1, auto = 2, always = 3
    public static func from(string: String?) -> FixExtensionMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum MoveDeleteDirsMode: Int, Codable, Sendable, CaseIterable {
    case never = 1, auto = 2, always = 3
    public static func from(string: String?) -> MoveDeleteDirsMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum TrimScanFilesMode: Int, Codable, Sendable, CaseIterable {
    case never = 1, auto = 2, always = 3
    public static func from(string: String?) -> TrimScanFilesMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum PreferRevision: Int, Codable, Sendable, CaseIterable {
    case older = 1, newer = 2
    public static func from(string: String?) -> PreferRevision? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum PreferFiletype: Int, Codable, Sendable, CaseIterable {
    case plain = 1, archive = 2
    public static func from(string: String?) -> PreferFiletype? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum PlaylistMode: Int, Codable, Sendable, CaseIterable {
    case multiple = 1, always = 2
    public static func from(string: String?) -> PlaylistMode? {
        guard let s = string?.lowercased() else { return nil }
        return allCases.first { String(describing: $0).lowercased() == s }
    }
}

public enum ZipFormat: String, Codable, Sendable, CaseIterable {
    case torrentZip = "TORRENTZIP"
    case rvzstd = "RVZSTD"
    public static func from(string: String?) -> ZipFormat? {
        guard let s = string?.uppercased() else { return nil }
        return allCases.first { $0.rawValue.uppercased() == s }
    }
}
