import Foundation

/// Create `.m3u` playlists for multi-disc games.
public final class PlaylistCreator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: PlaylistCreator.self))
    }

    public func write(dat: DAT, candidates: [WriteCandidate]) async throws -> [String] {
        guard options.shouldPlaylist() else { return [] }
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to create playlists for")
            return []
        }

        prefixedLogger.trace("\(dat.getName()): writing playlists")
        await progressBar.setSymbol(.writing)
        await progressBar.resetProgress(candidates.count)

        var writtenPlaylistPaths: [String] = []
        var remainingCandidates = candidates

        remainingCandidates = try await withLimitedConcurrency(
            items: remainingCandidates,
            limit: options.getWriterThreads()
        ) { candidate in
            if let writtenFile = try await self.maybeWritePlaylist(dat: dat, candidates: candidate, playlistBasename: candidate.getGame().getName()) {
                writtenPlaylistPaths.append(writtenFile)
                return nil
            }
            return candidate
        }.compactMap { $0 }

        let gameNamesToCandidates = GameGrouper.groupMultiDiscGames(remainingCandidates) { $0.getGame().getName() }
        try await withLimitedConcurrency(
            items: Array(gameNamesToCandidates),
            limit: options.getWriterThreads()
        ) { gameName, gameCandidates in
            if let writtenFile = try await self.maybeWritePlaylist(dat: dat, candidates: gameCandidates, playlistBasename: gameName) {
                writtenPlaylistPaths.append(writtenFile)
            }
        }

        prefixedLogger.trace("\(dat.getName()): done writing playlists")
        return writtenPlaylistPaths
    }

    private func maybeWritePlaylist(
        dat: DAT,
        candidates: [WriteCandidate],
        playlistBasename: String
    ) async throws -> String? {
        return try await maybeWritePlaylist(dat: dat, candidates: candidates, playlistBasename: playlistBasename)
    }

    private func maybeWritePlaylist(
        dat: DAT,
        candidates: WriteCandidate,
        playlistBasename: String
    ) async throws -> String? {
        return try await maybeWritePlaylist(dat: dat, candidates: [candidates], playlistBasename: playlistBasename)
    }

    private func maybeWritePlaylist(
        dat: DAT,
        candidates: [WriteCandidate],
        playlistBasename: String
    ) async throws -> String? {
        let playlistFiles = candidates
            .flatMap { $0.getRomsWithFiles() }
            .map { options.shouldWrite() ? $0.getOutputFile() : $0.getInputFile() }
            .filter { file in
                options.getPlaylistExtensions().contains { ext in
                    file.getFilePath().lowercased().hasSuffix(ext.lowercased())
                }
            }
            .uniqued(by: \.getFilePath)

        guard !playlistFiles.isEmpty else { return nil }
        if options.getPlaylistMode() == .multiple, playlistFiles.count < 2 { return nil }

        await progressBar.incrementInProgress()

        let commonDirectory = Self.getCommonDirectory(files: playlistFiles)
        let playlistLines = playlistFiles
            .map { file -> String in
                file.getFilePath()
                    .dropFirst(commonDirectory.count)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/\\"))
                    .replacingOccurrences(of: "\\", with: "/")
            }
            .sorted()
            .joined(separator: "\n") + "\n"

        if !(await FsUtil.exists(commonDirectory)) {
            try await FsUtil.mkdir(commonDirectory, recursive: true)
        }

        let playlistLocation = (commonDirectory as NSString).appendingPathComponent("\(playlistBasename).m3u")
        prefixedLogger.info("\(dat.getName()): creating playlist '\(playlistLocation)'")
        try await FsUtil.writeFile(playlistLocation, contents: playlistLines)
        return playlistLocation
    }

    private static func getCommonDirectory(files: [File]) -> String {
        guard files.count > 1 else {
            return (files[0].getFilePath() as NSString).deletingLastPathComponent
        }

        let fileDirsSplit = files.map { file -> [String] in
            (file.getFilePath() as NSString).deletingLastPathComponent
                .split(separator: "/")
                .map(String.init)
        }

        let maxDepth = fileDirsSplit.map(\.count).max() ?? 0
        var lastCommonDir = ""
        var depth = 0
        while depth <= maxDepth {
            let fileSubPaths = fileDirsSplit.map { $0.prefix(depth).joined(separator: "/") }
            if fileSubPaths.contains(where: { $0 != fileSubPaths[0] }) { break }
            lastCommonDir = fileSubPaths[0]
            depth += 1
        }
        return lastCommonDir
    }
}

private func withLimitedConcurrency<T, R>(
    items: [T],
    limit: Int,
    _ body: @escaping (T) async throws -> R
) async throws -> [R] {
    try await withThrowingTaskGroup(of: (Int, R).self) { group in
        var results = Array<R?>(repeating: nil, count: items.count)
        var nextIndex = 0

        func addNext() {
            guard nextIndex < items.count else { return }
            let index = nextIndex
            nextIndex += 1
            group.addTask {
                (index, try await body(items[index]))
            }
        }

        for _ in 0..<min(limit, items.count) { addNext() }

        while let (index, value) = try await group.next() {
            results[index] = value
            addNext()
        }

        return results.compactMap { $0 }
    }
}

private func withLimitedConcurrency<T, R>(
    items: [(String, [T])],
    limit: Int,
    _ body: @escaping (String, [T]) async throws -> R
) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
        var iterator = items.makeIterator()
        for _ in 0..<min(limit, items.count) {
            guard let item = iterator.next() else { break }
            group.addTask { try await body(item.0, item.1) }
        }
        while try await group.next() != nil {
            guard let item = iterator.next() else { continue }
            group.addTask { try await body(item.0, item.1) }
        }
    }
}

private extension Array {
    func uniqued<T: Hashable>(by keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}
