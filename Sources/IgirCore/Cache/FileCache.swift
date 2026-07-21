import Foundation
import IgirPackages

/// Persistent cache of file metadata keyed by file path or checksum.
public final class FileCache: @unchecked Sendable {
    public static let version = 6

    private enum ValueType: String {
        case fileChecksums = "F"
        case archiveChecksums = "A"
        case romHeader = "H"
        case fileSignature = "S"
        case romPadding = "P"
        case tzValidation = "Z"
    }

    private static let validationResultVersion = 3

    private var cache = Cache<CacheValue>()
    private var enabled = true
    private let prefixedLogger = logger.child("FileCache")

    public init() {}

    public func disable() { enabled = false }

    public func loadFile(_ cacheFilePath: String) async throws {
        prefixedLogger.trace("loading: \(cacheFilePath)")

        cache = try await Cache<CacheValue>(props: CacheProps(
            filePath: cacheFilePath,
            fileFlushMillis: 5 * 60 * 1000,
            saveOnExit: true
        )).load()

        let oldVersions = (1..<Self.version).map(String.init).joined(separator: "|")
        if let regex = try? NSRegularExpression(pattern: "^V(\(oldVersions))\\|") {
            await cache.delete(matching: regex)
        }

        let valueTypes = ["F", "A", "H", "S", "Z", "P"].joined(separator: "|")
        if let regex = try? NSRegularExpression(pattern: "\\|(?!(\(valueTypes)))[^|]+$") {
            await cache.delete(matching: regex)
        }
        if let regex = try? NSRegularExpression(pattern: "\\|[HSZ]\\d+$") {
            await cache.delete(matching: regex)
        }

        prefixedLogger.trace("loaded: \(cacheFilePath)")
    }

    public func save() async throws {
        guard enabled else { return }
        let cachePath = await cache.getFilePath() ?? ""
        prefixedLogger.trace("saving: \(cachePath)")
        try await cache.save()
        prefixedLogger.trace("saved: \(cachePath)")
    }

    public func getOrComputeFileChecksums(
        _ filePath: String,
        checksumBitmask: Int,
        callback: FileChecksums.ReadCallback? = nil,
        shouldForceRecompute: Bool = false
    ) async throws -> File {
        let stats = try await FsUtil.stat(filePath)
        let cacheKey = getCacheKey(filePath: filePath, fileSubIdentifier: nil, valueType: .fileChecksums)
        let bitmask = ChecksumBitmask(rawValue: checksumBitmask)
        let sendableCallback = callback.map { cb in
            { @Sendable (progress: Int, total: Int?) in cb(progress, total) }
        }

        let cachedValue = try await cache.getOrCompute(cacheKey) { _ in
            let checksums = try await FileChecksums.hashFile(
                filePath,
                checksumBitmask: bitmask,
                callback: sendableCallback
            )
            let file = try await File.fileOf(FileProps(
                filePath: filePath,
                size: Int(stats.size),
                checksumBitmask: bitmask,
                crc32: checksums.crc32,
                md5: checksums.md5,
                sha1: checksums.sha1,
                sha256: checksums.sha256
            ))
            return CacheValue(
                fileSize: Int(stats.size),
                modifiedTimeSec: stats.mtimeS,
                value: .fileProps(file.toFileProps())
            )
        } shouldRecompute: { cached in
            if shouldForceRecompute { return true }
            if cached.fileSize != Int(stats.size) { return true }
            if cached.modifiedTimeSec != stats.mtimeS { return true }
            guard case .fileProps(let props) = cached.value else { return true }
            let existing = Self.bitmaskFromProps(props)
            let remaining = checksumBitmask & ~existing
            return remaining != 0
        }

        guard case .fileProps(let props) = cachedValue.value else {
            throw IgirException("invalid cache entry for \(filePath)")
        }
        return try await File.fileOfObject(filePath: filePath, props: props)
    }

    public func getOrComputeArchiveChecksums<A: Archive>(
        _ archive: A,
        checksumBitmask: Int,
        shouldForceRecompute: Bool = false,
        callback: FileChecksums.ReadCallback? = nil,
        shouldForceChecksumCalculation: Bool = false
    ) async throws -> [ArchiveEntry<A>] {
        let stats = try await FsUtil.stat(archive.getFilePath())
        if stats.size == 0 { return [] }

        let cacheKey = getCacheKey(
            filePath: archive.getFilePath(),
            fileSubIdentifier: String(describing: type(of: archive)),
            valueType: .archiveChecksums
        )
        let bitmask = ChecksumBitmask(rawValue: checksumBitmask)
        let sendableCallback = callback.map { cb in
            { @Sendable (progress: Int, total: Int?) in cb(progress, total) }
        }

        let cachedValue = try await cache.getOrCompute(cacheKey) { _ in
            let rawEntries = try await archive.getArchiveEntries(
                checksumBitmask: bitmask,
                callback: sendableCallback,
                shouldForceChecksumCalculation: shouldForceChecksumCalculation
            )
            let entries = rawEntries.compactMap { $0 as? ArchiveEntry<A> }
            return CacheValue(
                fileSize: Int(stats.size),
                modifiedTimeSec: stats.mtimeS,
                value: .archiveEntryProps(entries.map { $0.toEntryProps() })
            )
        } shouldRecompute: { cached in
            if shouldForceRecompute { return true }
            if cached.fileSize != Int(stats.size) { return true }
            if cached.modifiedTimeSec != stats.mtimeS { return true }
            guard case .archiveEntryProps(let entries) = cached.value else { return true }
            if entries.isEmpty { return true }
            let existing = Self.bitmaskFromArchiveProps(entries)
            let remaining = checksumBitmask & ~existing
            return remaining != 0
        }

        guard case .archiveEntryProps(let props) = cachedValue.value else {
            throw IgirException("invalid archive cache entry")
        }
        var result: [ArchiveEntry<A>] = []
        for entryProps in props {
            result.append(try await ArchiveEntry.entryOfObject(archive: archive, props: entryProps))
        }
        return result
    }

    public func getOrComputeFileHeader(_ file: File) async throws -> ROMHeader? {
        try await getOrComputeAny(
            file,
            valueType: .romHeader,
            currentVersion: ROMHeader.getKnownHeaderCount()
        ) {
            let header = try await file.createReadStream { readable in
                try await ROMHeader.headerFromFileStream(readable)
            }
            return header?.getName()
        } fromName: { ROMHeader.headerFromName($0) }
    }

    public func getOrComputeFileSignature(
        _ file: File,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> FileSignature? {
        try await getOrComputeAny(
            file,
            valueType: .fileSignature,
            currentVersion: FileSignature.signatures.count
        ) {
            let signature = try await file.createReadStream { readable in
                try await FileSignature.signatureFromFileStream(readable, callback: callback)
            }
            return signature?.getName()
        } fromName: { FileSignature.signatureFromName($0) }
    }

    private func getOrComputeAny<T>(
        _ file: File,
        valueType: ValueType,
        currentVersion: Int,
        runnable: @escaping () async throws -> String?,
        fromName: @escaping (String) -> T?
    ) async throws -> T? {
        if file.getSize() == 0 { return nil }

        var cacheKeys = getChecksumCacheKeys(file: file, valueType: valueType)
        let isUsingFilePathKey = cacheKeys.isEmpty
        if isUsingFilePathKey {
            cacheKeys = [getCacheKey(filePath: file.getFilePath(), fileSubIdentifier: nil, valueType: valueType)]
        }

        let stats = isUsingFilePathKey ? try await FsUtil.stat(file.getFilePath()) : nil

        let cachedValue = try await cache.getOrComputeAnyKeys(cacheKeys) {
            CacheValue(
                fileSize: stats.map { Int($0.size) },
                modifiedTimeSec: stats?.mtimeS,
                version: currentVersion,
                value: .string(try await runnable() ?? "")
            )
        } shouldRecompute: { cached in
            if let stats, cached.fileSize != Int(stats.size) { return true }
            if let stats, cached.modifiedTimeSec != stats.mtimeS { return true }
            guard case .string(let name) = cached.value else { return true }
            if name.isEmpty {
                return cached.version != currentVersion
            }
            return fromName(name) == nil
        }

        guard let cachedValue,
              case .string(let name) = cachedValue.value,
              !name.isEmpty else { return nil }
        return fromName(name)
    }

    public func getOrComputeFilePaddings(
        _ file: File,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> [ROMPadding] {
        if file.getSize() == 0 { return [] }

        let cacheKeys: [String] = {
            var keys = getChecksumCacheKeys(file: file, valueType: .romPadding)
            if keys.isEmpty {
                keys = [getCacheKey(filePath: file.getFilePath(), fileSubIdentifier: nil, valueType: .romPadding)]
            }
            return keys
        }()

        let activeChecksums = ChecksumBitmask.all.filter { file.getChecksumBitmask().contains($0) }
        let sendableCallback = callback.map { cb in
            { @Sendable (progress: Int, total: Int?) in cb(progress, total) }
        }
        let cachedResults = try await cache.getOrComputeAllKeys(cacheKeys) {
            let paddings = try await ROMPadding.paddingsFromFile(file, callback: sendableCallback)
            let paddingProps = paddings.map { $0.toROMPaddingProps() }
            var resultMap: [String: CacheValue] = [:]
            for (i, bitmask) in activeChecksums.enumerated() {
                let perType = paddingProps.map { props -> [String: String] in
                    var dict: [String: String] = [
                        "paddedSize": String(props.paddedSize),
                        "fillByte": String(props.fillByte),
                    ]
                    if bitmask == .crc32, let crc = props.crc32 { dict["crc32"] = crc }
                    if bitmask == .md5, let md5 = props.md5 { dict["md5"] = md5 }
                    if bitmask == .sha1, let sha1 = props.sha1 { dict["sha1"] = sha1 }
                    if bitmask == .sha256, let sha256 = props.sha256 { dict["sha256"] = sha256 }
                    return dict
                }
                resultMap[cacheKeys[i]] = CacheValue(value: .romPaddingProps(perType))
            }
            return resultMap
        }

        var fillByteToProps: [Int: ROMPaddingProps] = [:]
        for cacheValue in cachedResults.values {
            guard case .romPaddingProps(let list) = cacheValue.value else { continue }
            for element in list {
                let fillByte = Int(element["fillByte"] ?? "0") ?? 0
                var existing = fillByteToProps[fillByte] ?? ROMPaddingProps(
                    paddedSize: Int(element["paddedSize"] ?? "0") ?? 0,
                    fillByte: fillByte
                )
                if let crc = element["crc32"] { existing.crc32 = crc }
                if let md5 = element["md5"] { existing.md5 = md5 }
                if let sha1 = element["sha1"] { existing.sha1 = sha1 }
                if let sha256 = element["sha256"] { existing.sha256 = sha256 }
                fillByteToProps[fillByte] = existing
            }
        }
        return fillByteToProps.values.map { ROMPadding($0) }
    }

    public func getOrComputeTzValidation(
        _ zip: Zip,
        shouldForceRecompute: Bool = false
    ) async throws -> ValidationResult {
        guard await FsUtil.exists(zip.getFilePath()) else { return .invalid }

        let stats = try await FsUtil.stat(zip.getFilePath())
        let cacheKey = getCacheKey(filePath: zip.getFilePath(), fileSubIdentifier: nil, valueType: .tzValidation)

        let cachedValue = try await cache.getOrCompute(cacheKey) { _ in
            let result: ValidationResult
            do {
                result = try await TZValidator.validate(ZipReader(zipFilePath: zip.getFilePath()))
            } catch {
                result = .invalid
            }
            return CacheValue(
                fileSize: Int(stats.size),
                modifiedTimeSec: stats.mtimeS,
                version: Self.validationResultVersion,
                value: .string(String(result.rawValue))
            )
        } shouldRecompute: { cached in
            if shouldForceRecompute { return true }
            if cached.fileSize != Int(stats.size) { return true }
            if cached.modifiedTimeSec != stats.mtimeS { return true }
            guard case .string(let key) = cached.value else { return true }
            guard let result = ValidationResult(rawValue: Int(key) ?? -1) else { return true }
            if result == .invalid {
                return cached.version != Self.validationResultVersion
            }
            return false
        }

        guard case .string(let key) = cachedValue.value,
              let result = ValidationResult(rawValue: Int(key) ?? -1) else {
            return .invalid
        }
        return result
    }

    private func getChecksumCacheKeys(file: File, valueType: ValueType) -> [String] {
        let entries: [(ChecksumBitmask, String?)] = [
            (.crc32, file.getCrc32().map { "\($0):\(file.getSize())" }),
            (.md5, file.getMd5()),
            (.sha1, file.getSha1()),
            (.sha256, file.getSha256()),
        ]
        return entries.compactMap { bitmask, checksum in
            guard file.getChecksumBitmask().contains(bitmask), let checksum else { return nil }
            return getCacheKey(filePath: "", fileSubIdentifier: checksum, valueType: valueType)
        }
    }

    private func getCacheKey(filePath: String, fileSubIdentifier: String?, valueType: ValueType) -> String {
        "V\(Self.version)|\(filePath)|\(fileSubIdentifier ?? "")|\(valueType.rawValue)"
    }

    private static func bitmaskFromProps(_ props: [String: String]) -> Int {
        var mask = 0
        if props["crc32"] != nil { mask |= ChecksumBitmask.crc32.rawValue }
        if props["md5"] != nil { mask |= ChecksumBitmask.md5.rawValue }
        if props["sha1"] != nil { mask |= ChecksumBitmask.sha1.rawValue }
        if props["sha256"] != nil { mask |= ChecksumBitmask.sha256.rawValue }
        return mask
    }

    private static func bitmaskFromArchiveProps(_ entries: [[String: String]]) -> Int {
        var mask = 0
        if entries.allSatisfy({ $0["crc32"] != nil }) { mask |= ChecksumBitmask.crc32.rawValue }
        if entries.allSatisfy({ $0["md5"] != nil }) { mask |= ChecksumBitmask.md5.rawValue }
        if entries.allSatisfy({ $0["sha1"] != nil }) { mask |= ChecksumBitmask.sha1.rawValue }
        if entries.allSatisfy({ $0["sha256"] != nil }) { mask |= ChecksumBitmask.sha256.rawValue }
        return mask
    }
}
