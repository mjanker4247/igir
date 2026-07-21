import Foundation

public typealias ChecksumsToFiles = [String: [File]]

public struct AllChecksums: Sendable {
    public let crc32: ChecksumsToFiles
    public let md5: ChecksumsToFiles
    public let sha1: ChecksumsToFiles
    public let sha256: ChecksumsToFiles
}

/// Lookup table of files indexed by checksum.
public final class IndexedFiles: @unchecked Sendable {
    private let crc32: ChecksumsToFiles
    private let md5: ChecksumsToFiles
    private let sha1: ChecksumsToFiles
    private let sha256: ChecksumsToFiles
    private var cachedFiles: [File]?

    private init(crc32: ChecksumsToFiles, md5: ChecksumsToFiles, sha1: ChecksumsToFiles, sha256: ChecksumsToFiles) {
        self.crc32 = crc32
        self.md5 = md5
        self.sha1 = sha1
        self.sha256 = sha256
    }

    public static func fromFiles(_ files: [File]) -> IndexedFiles {
        var crc32Raw: ChecksumsToFiles = [:]
        var crc32WithoutHeader: ChecksumsToFiles = [:]
        var crc32Padded: ChecksumsToFiles = [:]
        var md5Raw: ChecksumsToFiles = [:]
        var md5WithoutHeader: ChecksumsToFiles = [:]
        var md5Padded: ChecksumsToFiles = [:]
        var sha1Raw: ChecksumsToFiles = [:]
        var sha1WithoutHeader: ChecksumsToFiles = [:]
        var sha1Padded: ChecksumsToFiles = [:]
        var sha256Raw: ChecksumsToFiles = [:]
        var sha256WithoutHeader: ChecksumsToFiles = [:]
        var sha256Padded: ChecksumsToFiles = [:]

        func append(_ map: inout ChecksumsToFiles, _ key: String, _ file: File) {
            map[key, default: []].append(file)
        }

        for file in files {
            if let crc = file.getCrc32() {
                append(&crc32Raw, "\(crc)|\(file.getSize())", file)
            }
            if let md5 = file.getMd5() { append(&md5Raw, md5, file) }
            if let sha1 = file.getSha1() { append(&sha1Raw, sha1, file) }
            if let sha256 = file.getSha256() { append(&sha256Raw, sha256, file) }

            if file.getFileHeader() != nil, let crc = file.getCrc32WithoutHeader() {
                append(&crc32WithoutHeader, "\(crc)|\(file.getSizeWithoutHeader())", file)
            }
            if let md5 = file.getMd5WithoutHeader() { append(&md5WithoutHeader, md5, file) }
            if let sha1 = file.getSha1WithoutHeader() { append(&sha1WithoutHeader, sha1, file) }
            if let sha256 = file.getSha256WithoutHeader() { append(&sha256WithoutHeader, sha256, file) }

            for padding in file.getPaddings() {
                append(&crc32Padded, "\(padding.getCrc32() ?? "")|\(padding.getPaddedSize())", file)
                if let md5 = padding.getMd5() { append(&md5Padded, md5, file) }
                if let sha1 = padding.getSha1() { append(&sha1Padded, sha1, file) }
                if let sha256 = padding.getSha256() { append(&sha256Padded, sha256, file) }
            }
        }

        return IndexedFiles(
            crc32: combineMaps(crc32Raw, crc32WithoutHeader, crc32Padded),
            md5: combineMaps(md5Raw, md5WithoutHeader, md5Padded),
            sha1: combineMaps(sha1Raw, sha1WithoutHeader, sha1Padded),
            sha256: combineMaps(sha256Raw, sha256WithoutHeader, sha256Padded)
        )
    }

    private static func combineMaps(_ withHeaders: ChecksumsToFiles, _ withoutHeaders: ChecksumsToFiles, _ padded: ChecksumsToFiles) -> ChecksumsToFiles {
        var result = withHeaders
        for (key, files) in withoutHeaders where result[key] == nil {
            result[key] = files
        }
        for (key, files) in padded where result[key] == nil {
            result[key] = files
        }
        return result
    }

    public func getFiles() -> [File] {
        if let cachedFiles { return cachedFiles }
        let all = (crc32.values + md5.values + sha1.values + sha256.values).flatMap { $0 }
        var seen = Set<String>()
        let unique = all.filter { file in
            let key = file.toString()
            guard !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
        cachedFiles = unique
        return unique
    }

    public func getFilesByFilePath() -> [String: [File]] {
        var map: [String: [File]] = [:]
        for file in getFiles() {
            map[file.getFilePath(), default: []].append(file)
        }
        return map
    }

    public func getSize() -> Int { getFiles().count }

    public func findFiles(_ file: File) -> [File] {
        findFiles(rom: nil, checksums: file)
    }

    public func findFiles(rom: ROM?) -> [File] {
        findFiles(rom: rom, checksums: rom)
    }

    private func findFiles(rom: ROM?, checksums: ChecksumProps & Sendable) -> [File] {
        var results: [File] = []
        func hex(_ value: String?) -> String? {
            value?.replacingOccurrences(of: "[^0-9a-f]", with: "", options: [.regularExpression, .caseInsensitive])
        }
        if let sha256 = hex(checksums.sha256) { results += self.sha256[sha256] ?? [] }
        if let sha1 = hex(checksums.sha1) { results += self.sha1[sha1] ?? [] }
        if let md5 = hex(checksums.md5) { results += self.md5[md5] ?? [] }
        if let crc32 = hex(checksums.crc32) {
            let size = (rom ?? checksums as? ROM)?.getSize() ?? (checksums as? File)?.getSize() ?? 0
            results += self.crc32["\(crc32)|\(size)"] ?? []
        }
        var seen = Set<String>()
        return results.filter { f in
            let key = f.toString()
            guard !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
    }
}
