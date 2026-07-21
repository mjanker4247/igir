import Algorithms
import Foundation

/// Recycle any unknown files in the output directory, if applicable.
public final class DirectoryCleaner: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DirectoryCleaner.self))
    }

    /// Clean some directories, excluding some files.
    public func clean(dirsToClean: [String], filesToExclude: [File]) async throws -> [String] {
        guard options.shouldWrite() else {
            // We shouldn't cause any change to the output directory
            return []
        }

        // If nothing was written, then don't clean anything
        guard !filesToExclude.isEmpty else {
            prefixedLogger.trace("no files were written, not cleaning output")
            return []
        }

        prefixedLogger.trace("cleaning files in output")
        progressBar.setSymbol(ProgressBarSymbol.fileScanning)
        progressBar.resetProgress(0)

        // If there is nothing to clean, then don't do anything
        let filesToClean = try await options.scanOutputFilesWithoutCleanExclusions(
            outputDirs: dirsToClean,
            writtenFiles: filesToExclude
        ) { increment in
            self.progressBar.incrementTotal(increment)
        }
        guard !filesToClean.isEmpty else {
            prefixedLogger.debug("no files to clean")
            return []
        }

        progressBar.setSymbol(ProgressBarSymbol.recycling)

        prefixedLogger.trace(
            "cleaning \(IntlUtil.toLocaleString(filesToClean.count)) file\(filesToClean.count == 1 ? "" : "s")"
        )
        progressBar.resetProgress(filesToClean.count)
        if options.getCleanDryRun() {
            prefixedLogger.info(
                "paths skipped from cleaning (dry run):\n\(filesToClean.map { "  \($0)" }.joined(separator: "\n"))"
            )
        } else if let cleanBackupDir = options.getCleanBackup() {
            await backupFiles(backupDir: cleanBackupDir, filePaths: filesToClean)
        } else {
            await trashOrDelete(filesToClean)
        }

        var emptyDirs = await Self.getEmptyDirs(dirsToClean)
        while !emptyDirs.isEmpty {
            progressBar.resetProgress(emptyDirs.count)
            prefixedLogger.trace(
                "cleaning \(IntlUtil.toLocaleString(emptyDirs.count)) empty director\(emptyDirs.count == 1 ? "y" : "ies")"
            )
            if options.getCleanDryRun() {
                prefixedLogger.info(
                    "paths skipped from cleaning (dry run):\n\(emptyDirs.map { "  \($0)" }.joined(separator: "\n"))"
                )
            } else {
                await trashOrDelete(emptyDirs)
            }
            // Deleting some empty directories could leave others newly empty
            emptyDirs = await Self.getEmptyDirs(dirsToClean)
        }

        prefixedLogger.trace("done cleaning files in output")
        return filesToClean.sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private func trashOrDelete(_ filePaths: [String]) async {
        // Prefer recycling...
        for filePathsChunk in filePaths.chunked(into: Defaults.outputCleanerBatchSize) {
            progressBar.setInProgress(filePathsChunk.count)
            prefixedLogger.info(
                "recycling cleaned path\(filePathsChunk.count == 1 ? "" : "s"):\n\(filePathsChunk.map { "  \($0)" }.joined(separator: "\n"))"
            )
            do {
                try await Self.trash(filePathsChunk)
            } catch {
                prefixedLogger.warn(
                    "failed to recycle \(filePathsChunk.count) path\(filePathsChunk.count == 1 ? "" : "s"): \(error)"
                )
            }
            progressBar.incrementCompleted(filePathsChunk.count)
        }

        // ...but if that doesn't work, delete the leftovers
        var existingFilePaths: [String] = []
        for filePath in filePaths where await FsUtil.exists(filePath) {
            existingFilePaths.append(filePath)
        }
        if !existingFilePaths.isEmpty {
            progressBar.setSymbol(ProgressBarSymbol.deleting)
        }
        for filePathsChunk in existingFilePaths.chunked(into: Defaults.outputCleanerBatchSize) {
            prefixedLogger.info(
                "deleting cleaned path\(filePathsChunk.count == 1 ? "" : "s"):\n\(filePathsChunk.map { "  \($0)" }.joined(separator: "\n"))"
            )
            await withTaskGroup(of: Void.self) { group in
                for filePath in filePathsChunk {
                    group.addTask {
                        do {
                            try await FsUtil.rm(filePath, force: true)
                        } catch {
                            self.prefixedLogger.error("\(filePath): failed to delete: \(error)")
                        }
                    }
                }
            }
        }
    }

    private func backupFiles(backupDir: String, filePaths: [String]) async {
        let threads = max(options.getWriterThreads(), 1)
        await withTaskGroup(of: Void.self) { group in
            var iterator = filePaths.makeIterator()
            var running = 0

            func enqueue(_ filePath: String) {
                running += 1
                group.addTask {
                    self.progressBar.incrementInProgress(1)

                    var backupPath = (backupDir as NSString).appendingPathComponent(
                        (filePath as NSString).lastPathComponent
                    )
                    var increment = 0
                    while await FsUtil.exists(backupPath) {
                        increment += 1
                        let name = ((filePath as NSString).lastPathComponent as NSString).deletingPathExtension
                        let ext = (filePath as NSString).pathExtension
                        let suffix = ext.isEmpty ? "" : ".\(ext)"
                        backupPath = (backupDir as NSString).appendingPathComponent("\(name) (\(increment))\(suffix)")
                    }

                    self.prefixedLogger.info("moving cleaned path: \(filePath) -> \(backupPath)")
                    let backupPathDir = (backupPath as NSString).deletingLastPathComponent
                    if !(await FsUtil.exists(backupPathDir)) {
                        try? await FsUtil.mkdir(backupPathDir, recursive: true)
                    }
                    do {
                        _ = try await FsUtil.mv(oldPath: filePath, newPath: backupPath)
                    } catch {
                        self.prefixedLogger.warn("failed to move \(filePath) -> \(backupPath): \(error)")
                    }
                    self.progressBar.incrementCompleted(1)
                }
            }

            while running < threads, let filePath = iterator.next() {
                enqueue(filePath)
            }
            for await _ in group {
                running -= 1
                if let filePath = iterator.next() {
                    enqueue(filePath)
                }
            }
        }
    }

    private static func trash(_ filePaths: [String]) async throws {
        #if os(macOS) || os(iOS) || os(tvOS) || os(watchOS)
        for filePath in filePaths {
            var resultingURL: NSURL?
            try FileManager.default.trashItem(
                at: URL(fileURLWithPath: filePath),
                resultingItemURL: &resultingURL
            )
        }
        #else
        for filePath in filePaths {
            try await FsUtil.rm(filePath, force: true, recursive: true)
        }
        #endif
    }

    private static func getEmptyDirs(_ dirsToClean: [String]) async -> [String] {
        var results: [String] = []
        await withTaskGroup(of: [String].self) { group in
            var iterator = dirsToClean.makeIterator()
            var running = 0
            let limit = Defaults.maxFsThreads

            func enqueue(_ dir: String) {
                running += 1
                group.addTask { await getEmptyDirs(dir) }
            }

            while running < limit, let dir = iterator.next() {
                enqueue(dir)
            }
            for await dirs in group {
                results.append(contentsOf: dirs)
                running -= 1
                if let dir = iterator.next() {
                    enqueue(dir)
                }
            }
        }
        return Array(results.uniqued())
    }

    private static func getEmptyDirs(_ dirToClean: String) async -> [String] {
        guard await FsUtil.exists(dirToClean) else { return [] }

        let basenames: [String]
        do {
            basenames = try FileManager.default.contentsOfDirectory(atPath: dirToClean)
                .filter { FsUtil.isNotJunk($0) }
        } catch {
            return []
        }

        let subPaths = basenames.map { (dirToClean as NSString).appendingPathComponent($0) }
        var subDirs: [String] = []
        var subFiles: [String] = []

        await withTaskGroup(of: (String, Bool).self) { group in
            var iterator = subPaths.makeIterator()
            var running = 0
            let limit = Defaults.maxFsThreads

            func enqueue(_ subPath: String) {
                running += 1
                group.addTask {
                    (subPath, await FsUtil.isDirectory(subPath))
                }
            }

            while running < limit, let subPath = iterator.next() {
                enqueue(subPath)
            }
            for await (subPath, isDir) in group {
                if isDir {
                    subDirs.append(subPath)
                } else {
                    subFiles.append(subPath)
                }
                running -= 1
                if let next = iterator.next() {
                    enqueue(next)
                }
            }
        }

        if subDirs.isEmpty && subFiles.isEmpty {
            return [dirToClean]
        }

        var nested: [String] = []
        await withTaskGroup(of: [String].self) { group in
            var iterator = subDirs.makeIterator()
            var running = 0
            let limit = Defaults.maxFsThreads

            func enqueue(_ subDir: String) {
                running += 1
                group.addTask { await getEmptyDirs(subDir) }
            }

            while running < limit, let subDir = iterator.next() {
                enqueue(subDir)
            }
            for await dirs in group {
                nested.append(contentsOf: dirs)
                running -= 1
                if let subDir = iterator.next() {
                    enqueue(subDir)
                }
            }
        }
        return nested
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return isEmpty ? [] : [self] }
        var chunks: [[Element]] = []
        var index = 0
        while index < count {
            chunks.append(Array(self[index..<Swift.min(index + size, count)]))
            index += size
        }
        return chunks
    }
}
