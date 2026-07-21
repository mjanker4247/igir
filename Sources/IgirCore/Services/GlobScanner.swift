import Foundation
import Glob

/// File path globbing backed by swift-glob.
public enum GlobScanner {
    public static func scanPaths(
        _ patterns: [String],
        walkMode: WalkMode,
        walkCallback: FsWalkCallback? = nil,
        shouldRequireFiles: Bool = true
    ) async throws -> [String] {
        let uniquePatterns = patterns.reduce(into: [String]()) { result, pattern in
            if !result.contains(pattern) { result.append(pattern) }
        }

        var globbedPaths: [String] = []
        for pattern in uniquePatterns {
            let paths = try await globPath(pattern, walkMode: walkMode, walkCallback: walkCallback)
            globbedPaths.append(contentsOf: paths)
        }

        if shouldRequireFiles, globbedPaths.isEmpty, !patterns.isEmpty {
            let quoted = patterns.map { "'\($0)'" }.joined(separator: ", ")
            let label = patterns.count == 1 ? "directory" : "directories"
            throw IgirException("no files found in \(label): \(quoted)")
        }

        return globbedPaths.reduce(into: [String]()) { result, path in
            if !result.contains(path) { result.append(path) }
        }
    }

    public static func scanPathsWithoutExclusions(
        include: [String],
        exclude: [String],
        walkMode: WalkMode,
        walkCallback: FsWalkCallback? = nil,
        shouldRequireIncludeFiles: Bool = true
    ) async throws -> [String] {
        let includePaths = try await scanPaths(
            include,
            walkMode: walkMode,
            walkCallback: walkCallback,
            shouldRequireFiles: shouldRequireIncludeFiles
        )
        let excludePaths = try await scanPaths(exclude, walkMode: walkMode, shouldRequireFiles: false)
        let excludeSet = Set(excludePaths)
        return includePaths.filter { excludeSet.isEmpty || !excludeSet.contains($0) }
    }

    private static func globPath(
        _ inputPath: String,
        walkMode: WalkMode,
        walkCallback: FsWalkCallback? = nil
    ) async throws -> [String] {
        if inputPath == "/dev/null" || inputPath.hasPrefix("/dev/null/") {
            return []
        }

        if await FsUtil.isDirectory(inputPath) {
            let walked = await FsUtil.walk(inputPath, walkMode: walkMode, callback: walkCallback)
            return walked.map { ($0 as NSString).standardizingPath }
        }

        if await FsUtil.exists(inputPath) {
            walkCallback?(1)
            return [(inputPath as NSString).standardizingPath]
        }

        let sanitized = sanitizeGlobPattern(inputPath)
        guard !sanitized.isEmpty else { return [] }

        if UrlUtil.canParse(inputPath) {
            walkCallback?(1)
            return [inputPath]
        }

        let baseDirectory = directoryForGlobPattern(sanitized)
        let patternString = patternRelativeToDirectory(sanitized, baseDirectory: baseDirectory)

        guard let globPattern = try? Pattern(patternString) else {
            return []
        }

        let baseURL = URL(fileURLWithPath: baseDirectory, isDirectory: true)
        let onlyFiles = walkMode == .files
        let onlyDirectories = walkMode == .directories

        var matches: [String] = []
        let search = Glob.search(directory: baseURL, include: [globPattern], exclude: [])
        for try await url in search {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if onlyFiles, isDirectory.boolValue { continue }
            if onlyDirectories, !isDirectory.boolValue { continue }
            matches.append(url.standardizedFileURL.path)
        }

        if matches.isEmpty { return [] }
        walkCallback?(matches.count)
        return matches.map { ($0 as NSString).standardizingPath }
    }

    private static func directoryForGlobPattern(_ pattern: String) -> String {
        let globChars = CharacterSet(charactersIn: "*?[{")
        if let index = pattern.firstIndex(where: { globChars.contains($0.unicodeScalars.first!) }) {
            let prefix = String(pattern[..<index])
            if prefix.isEmpty { return FileManager.default.currentDirectoryPath }
            if prefix.hasSuffix("/") {
                return (prefix as NSString).standardizingPath
            }
            let dir = (prefix as NSString).deletingLastPathComponent
            return dir.isEmpty ? FileManager.default.currentDirectoryPath : (dir as NSString).standardizingPath
        }
        return FileManager.default.currentDirectoryPath
    }

    private static func patternRelativeToDirectory(_ pattern: String, baseDirectory: String) -> String {
        let normalizedBase = (baseDirectory as NSString).standardizingPath
        let normalizedPattern = (pattern as NSString).standardizingPath
        if normalizedPattern.hasPrefix(normalizedBase + "/") {
            return String(normalizedPattern.dropFirst(normalizedBase.count + 1))
        }
        if normalizedPattern.hasPrefix("./") {
            return String(normalizedPattern.dropFirst(2))
        }
        return pattern
    }

    /// Escapes glob metacharacters for use in literal path segments.
    private static func sanitizeGlobPattern(_ globPattern: String) -> String {
        var pattern = globPattern
        #if os(Windows)
        if !pattern.contains("/") {
            pattern = pattern.replacingOccurrences(of: "\\", with: "/")
        }
        #endif

        pattern = pattern.replacingOccurrences(
            of: #"(^|[^?*+@!\\])\(([^|)]+)\)"#,
            with: "$1{\\(,}$2{\\),}",
            options: .regularExpression
        )
        pattern = pattern.replacingOccurrences(
            of: #"\{([^.,}]+)\}"#,
            with: "{\\{,}$1{\\},}",
            options: .regularExpression
        )
        pattern = pattern.replacingOccurrences(
            of: #"\[([^\]]+)\]"#,
            with: "{[$1],\\[$1\\]}",
            options: .regularExpression
        )
        return pattern
    }

    /// Glob-style path matching (backed by swift-glob).
    public static func isMatch(_ path: String, _ pattern: String) -> Bool {
        isMatch(path, [pattern])
    }

    public static func isMatch(_ path: String, _ patterns: [String]) -> Bool {
        guard !patterns.isEmpty else { return false }
        return patterns.contains { pattern in
            guard !pattern.isEmpty, let glob = try? Pattern(pattern) else { return false }
            return glob.match(path)
        }
    }
}
