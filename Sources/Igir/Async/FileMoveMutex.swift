import Foundation

/// Coordinates input files being moved, remembering prior destinations.
public actor FileMoveMutex {
    private let keyedMutex: KeyedMutex
    private var movedFiles: [String: String] = [:]

    public init(maxLocks: Int? = nil) {
        keyedMutex = KeyedMutex(maxSize: maxLocks)
    }

    public func runExclusiveForKeys<T: Sendable>(
        _ keys: [String],
        _ runnable: @Sendable () async throws -> T
    ) async throws -> T {
        try await keyedMutex.runExclusiveForKeys(keys, runnable)
    }

    public func moveFile<T: Sendable>(
        inputFilePath: String,
        _ runnable: @Sendable (_ movedFile: String?) async throws -> (T, String?)
    ) async throws -> T {
        try await keyedMutex.runExclusiveForKey(inputFilePath) {
            try await self.performMove(inputFilePath: inputFilePath, runnable)
        }
    }

    public func getMovedLocationUnsafe(filePath: String) -> String? {
        movedFiles[filePath]
    }

    private func performMove<T: Sendable>(
        inputFilePath: String,
        _ runnable: @Sendable (_ movedFile: String?) async throws -> (T, String?)
    ) async throws -> T {
        let movedFile = movedFiles[inputFilePath]
        let (result, outputFilePath) = try await runnable(movedFile)
        if let outputFilePath {
            movedFiles[inputFilePath] = outputFilePath
        }
        return result
    }
}
