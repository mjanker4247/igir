import Foundation

/// Protocol used by CandidateWriterSemaphore to limit concurrent writes by output path.
public protocol WriteCandidateProtocol: Sendable {
    func getName() -> String
    func getOutputFilePaths() -> [String]
}

/// Limits concurrent candidate writes with per-output-path exclusion.
public actor CandidateWriterSemaphore {
    private let mappableSemaphore: MappableSemaphore
    private let outputPathsMutex = KeyedMutex(maxSize: 1000)

    public init(threads: Int) {
        self.mappableSemaphore = MappableSemaphore(threads: threads)
    }

    public func openLocks() async -> Int {
        await mappableSemaphore.openLocks()
    }

    public func map<T: Sendable>(
        candidates: [any WriteCandidateProtocol],
        callback: @escaping @Sendable (any WriteCandidateProtocol) async throws -> T
    ) async throws -> [T] {
        let candidatesSorted = candidates.sorted { a, b in
            let aCount = a.getOutputFilePaths().count
            let bCount = b.getOutputFilePaths().count
            if aCount != bCount { return aCount < bCount }
            return a.getName().localizedCompare(b.getName()) == .orderedAscending
        }

        return try await mappableSemaphore.map(candidatesSorted) { candidate in
            let outputFilePaths = candidate.getOutputFilePaths()
            return try await self.outputPathsMutex.runExclusiveForKeys(outputFilePaths) {
                try await callback(candidate)
            }
        }
    }
}
