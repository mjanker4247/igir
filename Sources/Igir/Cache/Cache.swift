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
public actor Cache<V: Codable & Sendable> {
    private var keyValues: [String: V] = [:]
    private let keyedMutex = KeyedMutex(maxSize: 1000)
    private var hasChanged = false
    private var saveToFileTimeout: Timer?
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

    public func has(_ key: String) async -> Bool {
        await keyedMutex.runExclusiveForKey(key) { keyValues[key] != nil }
    }

    public func keys() -> Set<String> { Set(keyValues.keys) }

    public func size() -> Int { keyValues.count }

    public func get(_ key: String) async -> V? {
        if let cached = getUnsafe(key) { return cached }
        return await keyedMutex.runExclusiveForKey(key) { getUnsafe(key) }
    }

    private func getUnsafe(_ key: String) -> V? { keyValues[key] }

    public func getOrCompute(
        _ key: String,
        runnable: @Sendable (String) async throws -> V,
        shouldRecompute: (@Sendable (V) async -> Bool)? = nil
    ) async throws -> V {
        if let cached = getUnsafe(key),
           shouldRecompute == nil || !(await shouldRecompute!(cached)) {
            return cached
        }

        return try await keyedMutex.runExclusiveForKey(key) {
            if let existing = keyValues[key],
               shouldRecompute == nil || !(await shouldRecompute!(existing)) {
                return existing
            }
            let val = try await runnable(key)
            setUnsafe(key, val)
            return val
        }
    }

    public func getOrComputeAllKeys(
        _ keys: [String],
        runnable: @Sendable () async throws -> [String: V]
    ) async throws -> [String: V] {
        if keys.isEmpty { return [:] }

        let values = keys.map { getUnsafe($0) }
        if values.allSatisfy({ $0 != nil }) {
            return Dictionary(uniqueKeysWithValues: zip(keys, values.map { $0! }))
        }

        await keyedMutex.acquireMultiple(keys)
        defer { Task { await keyedMutex.releaseMultiple(keys) } }

        let lockedValues = keys.map { keyValues[$0] }
        if lockedValues.allSatisfy({ $0 != nil }) {
            return Dictionary(uniqueKeysWithValues: zip(keys, lockedValues.map { $0! }))
        }

        let computed = try await runnable()
        for (key, value) in computed {
            setUnsafe(key, value)
        }
        return computed
    }

    public func getOrComputeAnyKeys(
        _ keys: [String],
        runnable: @Sendable () async throws -> V,
        shouldRecompute: (@Sendable (V) async -> Bool)? = nil
    ) async throws -> V? {
        if keys.isEmpty { return nil }

        let values = keys.map { getUnsafe($0) }
        if let first = values.compactMap({ $0 }).first,
           shouldRecompute == nil || !(await shouldRecompute!(first)) {
            return first
        }

        await keyedMutex.acquireMultiple(keys)
        defer { Task { await keyedMutex.releaseMultiple(keys) } }

        let firstDefined = keys.compactMap { keyValues[$0] }.first
        if let firstDefined,
           shouldRecompute == nil || !(await shouldRecompute!(firstDefined)) {
            return firstDefined
        }

        let computed = try await runnable()
        for key in keys {
            setUnsafe(key, computed)
        }
        return computed
    }

    public func set(_ key: String, _ val: V) async {
        await keyedMutex.runExclusiveForKey(key) { setUnsafe(key, val) }
    }

    private func setUnsafe(_ key: String, _ val: V) {
        let oldVal = keyValues[key]
        keyValues[key] = val
        if "\(val)" != "\(String(describing: oldVal))" {
            saveWithTimeout()
        }
    }

    public func delete(_ key: String) async {
        await deleteMatching { $0 == key }
    }

    public func delete(matching pattern: NSRegularExpression) async {
        await deleteMatching { pattern.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
    }

    private func deleteMatching(_ predicate: @Sendable (String) -> Bool) async {
        await keyedMutex.runExclusiveGlobally {
            for key in Array(keyValues.keys) where predicate(key) {
                keyValues.removeValue(forKey: key)
                hasChanged = true
            }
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

        saveToFileTimeout = Timer.setTimeout({ [weak self] in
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

        let tempFile = try await FsUtil.mktemp(filePath)
        do {
            let compressed = try gzip(json)
            try compressed.write(to: URL(fileURLWithPath: tempFile))

            let tempCache = try await Cache<V>(props: CacheProps(filePath: tempFile)).load()
            if tempCache.size() != keyValues.count {
                try await FsUtil.rm(tempFile, force: true)
                hasChanged = true
                return
            }

            try await FsUtil.mv(tempFile, filePath)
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
    private var caches: [Any] = []

    public func register(_ cache: Any) { caches.append(cache) }

    public func flushAll() async {
        for cache in caches {
            if let c = cache as? Cache<CacheValue> {
                try? await c.save()
            }
        }
    }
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

private extension KeyedMutex {
    func runExclusiveForKey<T: Sendable>(
        _ key: String,
        _ body: @Sendable () async throws -> T
    ) async rethrows -> T {
        await acquire(key)
        defer { Task { await release(key) } }
        return try await body()
    }
}
