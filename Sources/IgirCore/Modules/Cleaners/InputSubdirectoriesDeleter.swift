import Foundation

/// After all output files have been written, delete any empty subdirectories that had files moved
/// out of them. This needs to happen after all writing has finished to guarantee that we're done
/// reading input files from disk.
public final class InputSubdirectoriesDeleter: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(
            progressBar: progressBar,
            loggerPrefix: String(describing: InputSubdirectoriesDeleter.self)
        )
    }

    /// Delete empty input subdirectories that had files moved out of them.
    public func delete(movedRoms: [File]) async throws -> [String] {
        guard options.shouldMove() else {
            return []
        }

        if options.getMoveDeleteDirs() == .never {
            return []
        }

        if movedRoms.isEmpty && options.getMoveDeleteDirs() != .always {
            return []
        }

        prefixedLogger.trace("deleting empty input subdirectories")
        progressBar.setSymbol(ProgressBarSymbol.deleting)
        progressBar.resetProgress(0)

        let dirsToMaybeDelete: Set<String>
        if options.getMoveDeleteDirs() == .always {
            // Consider every subdirectory in the input directories
            dirsToMaybeDelete = Set(try await options.scanInputSubdirectories())
        } else {
            // Only consider subdirectories that had files moved out of them
            dirsToMaybeDelete = Set(movedRoms.map {
                ($0.getFilePath() as NSString).deletingLastPathComponent
            })
        }

        let inputPathsNormalized = Set(
            options.getInputPaths().map { ($0 as NSString).standardizingPath }
        )
        let deletedDirs = await walkAndDelete(
            Array(dirsToMaybeDelete),
            inputPathsNormalized: Array(inputPathsNormalized)
        )

        prefixedLogger.trace("done deleting empty input subdirectories")
        return deletedDirs
    }

    private func walkAndDelete(
        _ dirPaths: [String],
        inputPathsNormalized: [String]
    ) async -> [String] {
        var deletedDirs: [String] = []

        await withTaskGroup(of: String?.self) { group in
            var iterator = dirPaths.makeIterator()
            var running = 0
            let limit = Defaults.maxFsThreads

            func enqueue(_ dirPath: String) {
                running += 1
                group.addTask {
                    do {
                        let files = await FsUtil.walk(dirPath, walkMode: .files)
                        if files.isEmpty {
                            self.progressBar.incrementTotal(1)
                            self.progressBar.incrementInProgress(1)
                            try await FsUtil.rm(dirPath, force: true, recursive: true)
                            return dirPath
                        }
                    } catch {
                        // ignored
                    }
                    return nil
                }
            }

            while running < limit, let dirPath = iterator.next() {
                enqueue(dirPath)
            }
            for await deleted in group {
                if let deleted {
                    deletedDirs.append(deleted)
                }
                running -= 1
                if let dirPath = iterator.next() {
                    enqueue(dirPath)
                }
            }
        }

        let parentDirs = Set(
            deletedDirs
                .map { ($0 as NSString).deletingLastPathComponent }
                .filter { parentDir in
                    inputPathsNormalized.contains { inputPath in
                        parentDir.hasPrefix(inputPath) && parentDir != inputPath
                    }
                }
        )
        guard !parentDirs.isEmpty else { return deletedDirs }

        let deletedParentDirs = await walkAndDelete(
            Array(parentDirs),
            inputPathsNormalized: inputPathsNormalized
        )
        return deletedDirs + deletedParentDirs
    }
}
