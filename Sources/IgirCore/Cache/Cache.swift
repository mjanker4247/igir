import Foundation
import Gzip

public struct CacheProps: Sendable {
    public var filePath: String?
    public var fileFlushMillis: UInt64?
    public var saveOnExit: Bool = false

    public init(filePath: String? = nil, fileFlushMillis: UInt64? = nil, saveOnExit: Bool = false) {
        self.filePath = filePath
        self.fileFlushMillis = fileFlushMillis
        self.saveOnExit = saveOnExit
    }
}

/// An unbounded in-memory cache with optional gzip-compressed JSON persistence.
/// Isolation is provided by the actor; per-key mutexing from the TypeScript port is omitted.
public actor Cache<V: Codable & Sendable> {
    private var keyValues: [String: V] = [:]
    private var hasChanged = false
    private var saveToFileTimeout: IgirTimer?
    public let filePath: String?
    public let fileFlushMillis: UInt64?
    private var saveLocked = false

    public init(props: CacheProps? = nil) {
        self.filePath = props?.filePath
        self.fileFlushMillis = props?.fileFlushMillis
        if props?.saveOnExit == true {
            atexit {
                Task { await CacheRegistry.shared.flushAll() }
            }
        }
    }

    public func getFilePath() -> String? { filePath }

    public func has(_ key: String) -> Bool {
        keyValues[key] != nil
    }

    public func keys() -> Set<String> { Set(keyValues.keys) }

    public func size() -> Int { keyValues.count }

    public func get(_ key: String) -> V? {
        keyValues[key]
    }

    public func getOrCompute(
        _ key: String,
        runnable: @Sendable (String) async throws -> V,
        shouldRecompute: (@Sendable (V) async -> Bool)? = nil
    ) async throws -> V {
        if let cached = keyValues[key] {
            if let shouldRecompute {
                if !(await shouldRecompute(cached)) {
                    return cached
                }
            } else {
                return cached
            }
        }

        let val = try await runnable(key)
        setValue(key, val)
        return val
    }

    public func getOrComputeAllKeys(
        _ keys: [String],
        runnable: @Sendable () async throws -> [String: V]
    ) async throws -> [String: V] {
        if keys.isEmpty { return [:] }

        let values = keys.map { keyValues[$0] }
        if values.allSatisfy({ $0 != nil }) {
            return Dictionary(uniqueKeysWithValues: zip(keys, values.map { $0! }))
        }

        let computed = try await runnable()
        for (key, value) in computed {
            setValue(key, value)
        }
        return computed
    }

    public func getOrComputeAnyKeys(
        _ keys: [String],
        runnable: @Sendable () async throws -> V,
        shouldRecompute: (@Sendable (V) async -> Bool)? = nil
    ) async throws -> V? {
        if keys.isEmpty { return nil }

        if let first = keys.compactMap({ keyValues[$0] }).first {
            if let shouldRecompute {
                if !(await shouldRecompute(first)) {
                    return first
                }
            } else {
                return first
            }
        }

        let computed = try await runnable()
        for key in keys {
            setValue(key, computed)
        }
        return computed
    }

    public func set(_ key: String, _ val: V) {
        setValue(key, val)
    }

    private func setValue(_ key: String, _ val: V) {
        let oldVal = keyValues[key]
        keyValues[key] = val
        if "\(val)" != "\(String(describing: oldVal))" {
            saveWithTimeout()
        }
    }

    public func delete(_ key: String) {
        deleteMatching { $0 == key }
    }

    public func delete(matching pattern: NSRegularExpression) {
        deleteMatching { pattern.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
    }

    private func deleteMatching(_ predicate: (String) -> Bool) {
        for key in Array(keyValues.keys) where predicate(key) {
            keyValues.removeValue(forKey: key)
            hasChanged = true
        }
        saveWithTimeout()
    }

    public func load() async throws -> Cache<V> {
        guard let filePath, await FsUtil.exists(filePath) else { return self }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: filePath))
            let decompressed = try gunzip(data)
            guard !decompressed.isEmpty else { return self }
            let decoded = try JSONDecoder().decode([String: V].self, from: decompressed)
            keyValues = decoded
        } catch {
            // ignored — corrupt cache
        }
        return self
    }

    private func saveWithTimeout() {
        hasChanged = true
        guard filePath != nil, fileFlushMillis != nil, saveToFileTimeout == nil else { return }

        saveToFileTimeout = IgirTimer.setTimeout({ [weak self] in
            Task { try? await self?.save() }
        }, timeoutMillis: fileFlushMillis!)
    }

    public func save() async throws {
        guard !saveLocked else { return }
        saveLocked = true
        defer { saveLocked = false }

        if let saveToFileTimeout {
            saveToFileTimeout.cancel()
            self.saveToFileTimeout = nil
        }

        guard let filePath, hasChanged else { return }

        let json = try JSONEncoder().encode(keyValues)
        hasChanged = false

        let dirPath = (filePath as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(dirPath)) {
            try await FsUtil.mkdir(dirPath, recursive: true)
        }

        let tempFile = try await FsUtil.mktemp(prefix: filePath)
        do {
            let compressed = try gzip(json)
            try compressed.write(to: URL(fileURLWithPath: tempFile))

            let tempCache = try await Cache<V>(props: CacheProps(filePath: tempFile)).load()
            if await tempCache.size() != keyValues.count {
                try await FsUtil.rm(tempFile, force: true)
                hasChanged = true
                return
            }

            _ = try await FsUtil.mv(oldPath: tempFile, newPath: filePath)
        } catch {
            try? await FsUtil.rm(tempFile, force: true)
            hasChanged = true
        }
    }

    private func gzip(_ data: Data) throws -> Data {
        try data.gzipped()
    }

    private func gunzip(_ data: Data) throws -> Data {
        try data.gunzipped()
    }
}

/// Registry for save-on-exit caches.
public actor CacheRegistry {
    public static let shared = CacheRegistry()
    private var caches: [WeakCacheBox] = []

    public func register(_ cache: Cache<CacheValue>) {
        caches.append(WeakCacheBox(cache))
    }

    public func flushAll() async {
        for box in caches {
            if let cache = box.value {
                try? await cache.save()
            }
        }
    }
}

private final class WeakCacheBox: @unchecked Sendable {
    weak var value: Cache<CacheValue>?
    init(_ value: Cache<CacheValue>) { self.value = value }
}

/// Placeholder type for CacheRegistry — FileCache defines the real CacheValue.
public struct CacheValue: Codable, Sendable {
    public var fileSize: Int?
    public var modifiedTimeSec: Int?
    public var version: Int?
    public var value: CacheValuePayload?

    public init(
        fileSize: Int? = nil,
        modifiedTimeSec: Int? = nil,
        version: Int? = nil,
        value: CacheValuePayload? = nil
    ) {
        self.fileSize = fileSize
        self.modifiedTimeSec = modifiedTimeSec
        self.version = version
        self.value = value
    }
}

public enum CacheValuePayload: Codable, Sendable {
    case int(Int)
    case string(String)
    case fileProps([String: String])
    case archiveEntryProps([[String: String]])
    case romPaddingProps([[String: String]])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let i = try? container.decode(Int.self) { self = .int(i); return }
        if let s = try? container.decode(String.self) { self = .string(s); return }
        if let m = try? container.decode([String: String].self) { self = .fileProps(m); return }
        if let a = try? container.decode([[String: String]].self) {
            self = .archiveEntryProps(a)
            return
        }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "unknown cache payload")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let i): try container.encode(i)
        case .string(let s): try container.encode(s)
        case .fileProps(let m): try container.encode(m)
        case .archiveEntryProps(let a): try container.encode(a)
        case .romPaddingProps(let a): try container.encode(a)
        }
    }
}
