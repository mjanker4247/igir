import Foundation
import Glob

/// Glob-style path matching backed by swift-glob (replaces micromatch).
public enum Micromatch {
    public static func isMatch(_ path: String, _ patterns: String) -> Bool {
        isMatch(path, [patterns])
    }

    public static func isMatch(_ path: String, _ patterns: [String]) -> Bool {
        guard !patterns.isEmpty else { return false }
        return patterns.contains { pattern in
            guard !pattern.isEmpty, let glob = try? Pattern(pattern) else { return false }
            return glob.match(path)
        }
    }
}
