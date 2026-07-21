import Foundation

/// After all output files have been written, delete input files that were moved.
public final class MovedROMDeleter: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: MovedROMDeleter.self))
    }

    public func delete(
        indexedRoms: IndexedFiles,
        movedWriteCandidates: [WriteCandidate],
        writtenFilesToExclude: [File]
    ) async throws -> [String] {
        guard options.shouldMove() else { return [] }
        guard !movedWriteCandidates.isEmpty else { return [] }

        prefixedLogger.trace("deleting moved ROMs")
        progressBar.setSymbol(ProgressBarSymbol.datFiltering)

        var inputFiles = Set<String>()
        for candidate in movedWriteCandidates {
            for romWithFiles in candidate.getRomsWithFiles() {
                inputFiles.insert(romWithFiles.getInputFile().getFilePath())
            }
        }
        progressBar.resetProgress(inputFiles.count)
        prefixedLogger.trace(
            "considering \(IntlUtil.toLocaleString(inputFiles.count)) unique input paths for deletion"
        )

        var movedRomsByKey: [String: File] = [:]
        for writeCandidate in movedWriteCandidates {
            for romsWithFiles in writeCandidate.getRomsWithFiles() {
                let inputFile = romsWithFiles.getInputFile()
                var possibleDuplicates: [File]
                if let archiveFile = inputFile as? ArchiveFile {
                    possibleDuplicates = [archiveFile]
                } else {
                    possibleDuplicates = indexedRoms.findFiles(inputFile)
                }

                if options.shouldExtractRom(romsWithFiles.getRom()) || options.shouldZipRom(romsWithFiles.getRom()) {
                    // ok to delete all duplicate input files
                } else if let archiveFile = inputFile as? ArchiveFile {
                    let archiveTypeName = String(describing: type(of: archiveFile.getArchive()))
                    possibleDuplicates = possibleDuplicates.filter { matchedFile in
                        if let entry = matchedFile as? any ArchiveEntryProtocol {
                            return String(describing: type(of: entry.getArchive())) == archiveTypeName
                        }
                        if let matchedArchiveFile = matchedFile as? ArchiveFile {
                            return String(describing: type(of: matchedArchiveFile.getArchive())) == archiveTypeName
                        }
                        return false
                    }
                } else {
                    possibleDuplicates = possibleDuplicates.filter { matchedFile in
                        !(matchedFile is any ArchiveEntryProtocol || matchedFile is ArchiveFile)
                    }
                }

                for duplicate in possibleDuplicates {
                    movedRomsByKey[duplicate.toString()] = duplicate
                }
            }
        }
        let movedRoms = Array(movedRomsByKey.values)
        prefixedLogger.trace("expanded to \(IntlUtil.toLocaleString(movedRoms.count)) possible input files")

        let fullyConsumedFiles = filterOutPartiallyConsumedArchives(movedRoms, indexedRoms: indexedRoms)
        prefixedLogger.trace(
            "filtered to \(IntlUtil.toLocaleString(fullyConsumedFiles.count)) fully used input files"
        )

        let filePathsToDelete = Self.filterOutWrittenFiles(fullyConsumedFiles, writtenFilesToExclude: writtenFilesToExclude)
        prefixedLogger.trace(
            "filtered to \(IntlUtil.toLocaleString(filePathsToDelete.count)) non-output files"
        )

        progressBar.resetProgress(filePathsToDelete.count)
        var existingFilePaths: [String] = []
        for filePath in filePathsToDelete where await FsUtil.exists(filePath) {
            existingFilePaths.append(filePath)
        }

        if !existingFilePaths.isEmpty {
            progressBar.setSymbol(ProgressBarSymbol.deleting)
            progressBar.resetProgress(existingFilePaths.count)
            prefixedLogger.trace(
                "deleting \(IntlUtil.toLocaleString(existingFilePaths.count)) moved file\(existingFilePaths.count == 1 ? "" : "s")"
            )
        }

        let filePathChunks = existingFilePaths.chunked(into: Defaults.outputCleanerBatchSize)
        for filePathChunk in filePathChunks {
            progressBar.setInProgress(filePathChunk.count)
            prefixedLogger.info(
                "deleting moved file\(filePathChunk.count == 1 ? "" : "s"):\n\(filePathChunk.map { "  \($0)" }.joined(separator: "\n"))"
            )
            await withTaskGroup(of: Void.self) { group in
                for filePath in filePathChunk {
                    group.addTask {
                        do {
                            try await FsUtil.rm(filePath, force: true)
                        } catch {
                            self.prefixedLogger.error("\(filePath): failed to delete: \(error)")
                        }
                    }
                }
            }
            progressBar.incrementCompleted(filePathChunk.count)
            progressBar.setInProgress(0)
        }

        prefixedLogger.trace("done deleting moved ROMs")
        return existingFilePaths
    }

    private func filterOutPartiallyConsumedArchives(_ movedRoms: [File], indexedRoms: IndexedFiles) -> [String] {
        let groupedInputRoms = indexedRoms.getFilesByFilePath()
        let groupedMovedRoms = Self.groupFilesByFilePath(movedRoms)

        return groupedMovedRoms.compactMap { filePath, movedEntries in
            if movedEntries.count == 1 && !(movedEntries[0] is any ArchiveEntryProtocol) {
                return filePath
            }

            let movedEntryHashCodes = Set(movedEntries.map { $0.toString() })
            let inputFilesForPath = groupedInputRoms[filePath] ?? []

            let unmovedArchiveEntries = inputFilesForPath.compactMap { inputFile -> (any ArchiveEntryProtocol)? in
                guard let entry = inputFile as? any ArchiveEntryProtocol else { return nil }
                if movedEntryHashCodes.contains(inputFile.toString()) { return nil }
                if entry.getArchive() is ChdBinCue,
                   inputFile.getExtractedFilePath().lowercased().hasSuffix(".cue") {
                    return nil
                }
                return entry
            }

            if unmovedArchiveEntries.isEmpty {
                return filePath
            }

            let sortedEntries = unmovedArchiveEntries.sorted {
                $0.getEntryPath().localizedCompare($1.getEntryPath()) == .orderedAscending
            }
            prefixedLogger.warn(
                "\(filePath): not deleting moved file, \(IntlUtil.toLocaleString(unmovedArchiveEntries.count)) archive entr\(unmovedArchiveEntries.count == 1 ? "y was" : "ies were") unmatched:\n\(sortedEntries.map { "  \($0.getEntryPath())" }.joined(separator: "\n"))"
            )
            return nil
        }
    }

    private static func groupFilesByFilePath(_ files: [File]) -> [String: [File]] {
        files.reduce(into: [String: [File]]()) { map, file in
            let key = file.getFilePath()
            var filesForKey = map[key] ?? []
            filesForKey.append(file)
            map[key] = filesForKey.uniqued(by: { $0.toString() })
        }
    }

    private static func filterOutWrittenFiles(_ movedRoms: [String], writtenFilesToExclude: [File]) -> [String] {
        let writtenFilePaths = Set(writtenFilesToExclude.map { $0.getFilePath() })
        return movedRoms.filter { !writtenFilePaths.contains($0) }
    }
}

private extension Array {
    func uniqued(by key: (Element) -> String) -> [Element] {
        var seen = Set<String>()
        return filter { seen.insert(key($0)).inserted }
    }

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
