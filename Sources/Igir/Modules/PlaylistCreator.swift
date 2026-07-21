import Foundation

/// Create `.m3u` playlists for multi-disc games.
public final class PlaylistCreator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: PlaylistCreator.self))
    }

    public func write(dat: any DAT, candidates: [WriteCandidate]) async throws -> [String] {
        guard options.shouldPlaylist() else { return [] }
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to create playlists for")
            return []
        }

        prefixedLogger.trace("\(dat.getName()): writing playlists")
        progressBar.setSymbol(ProgressBarSymbol.writing)
        progressBar.resetProgress(candidates.count)

        let firstPass = try await withLimitedConcurrency(
            items: candidates,
            limit: options.getWriterThreads()
        ) { candidate -> (WriteCandidate?, String?) in
            if let writtenFile = try await self.maybeWritePlaylist(
                dat: dat,
                candidates: [candidate],
                playlistBasename: candidate.getGame().getName()
            ) {
                return (nil, writtenFile)
            }
            return (candidate, nil)
        }

        var writtenPlaylistPaths = firstPass.compactMap(\.1)
        let remainingCandidates = firstPass.compactMap(\.0)

        let gameNamesToCandidates = GameGrouper.groupMultiDiscGames(remainingCandidates) { $0.getGame().getName() }
        let multiDiscPaths = try await withLimitedConcurrency(
            items: Array(gameNamesToCandidates),
            limit: options.getWriterThreads()
        ) { item -> String? in
            let (gameName, gameCandidates) = item
            return try await self.maybeWritePlaylist(dat: dat, candidates: gameCandidates, playlistBasename: gameName)
        }
        writtenPlaylistPaths.append(contentsOf: multiDiscPaths.compactMap { $0 })

        prefixedLogger.trace("\(dat.getName()): done writing playlists")
        return writtenPlaylistPaths
    }

    private func maybeWritePlaylist(
        dat: any DAT,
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
            .uniqued(by: { $0.getFilePath() })

        guard !playlistFiles.isEmpty else { return nil }
        if options.getPlaylistMode() == .multiple, playlistFiles.count < 2 { return nil }

        progressBar.incrementInProgress(1)

        let commonDirectory = Self.getCommonDirectory(files: playlistFiles)
        let playlistLines = playlistFiles
            .map { file -> String in
                String(file.getFilePath()
                    .dropFirst(commonDirectory.count))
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
        try FsUtil.writeFile(playlistLocation, data: playlistLines)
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

        for _ in 0..<Swift.min(limit, items.count) { addNext() }

        while let (index, value) = try await group.next() {
            results[index] = value
            addNext()
        }

        return results.compactMap { $0 }
    }
}

private extension Array {
    func uniqued(by key: (Element) -> String) -> [Element] {
        var seen = Set<String>()
        return filter { seen.insert(key($0)).inserted }
    }
}
