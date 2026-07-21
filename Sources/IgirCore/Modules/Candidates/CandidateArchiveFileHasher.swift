import Foundation
import IgirTorrentZip

/// Calculate checksums for archive files deferred from candidate generation.
public final class CandidateArchiveFileHasher: Module {
    private let options: Options
    private let fileFactory: FileFactory
    private let mappableSemaphore: MappableSemaphore

    public init(
        options: Options,
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        mappableSemaphore: MappableSemaphore
    ) {
        self.options = options
        self.fileFactory = fileFactory
        self.mappableSemaphore = mappableSemaphore
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateArchiveFileHasher.self))
    }

    public func hash(dat: any DAT, candidates: [WriteCandidate]) async throws -> [WriteCandidate] {
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to hash ArchiveFiles for")
            return candidates
        }

        guard options.shouldTest() || options.getOverwriteInvalid() else {
            prefixedLogger.trace("\(dat.getName()): not testing or overwriting invalid files, no need")
            return candidates
        }

        let archiveFileCount = candidates.reduce(0) { sum, candidate in
            sum + Set(
                candidate.getRomsWithFiles()
                    .filter { romWithFilesNeedsProcessing($0) }
                    .map { $0.getInputFile().getFilePath() }
                    .filter { !$0.isEmpty }
            ).count
        }

        guard archiveFileCount > 0 else {
            prefixedLogger.trace("\(dat.getName()): no ArchiveFiles to hash")
            return candidates
        }

        prefixedLogger.trace(
            "\(dat.getName()): generating \(IntlUtil.toLocaleString(archiveFileCount)) hashed ArchiveFile candidate\(archiveFileCount == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.candidateHashing)
        progressBar.resetProgress(archiveFileCount)

        let hashedCandidates = try await hashArchiveFiles(dat: dat, candidates: candidates)
        prefixedLogger.trace("\(dat.getName()): done generating hashed ArchiveFile candidates")
        return hashedCandidates
    }

    private func hashArchiveFiles(dat: any DAT, candidates: [WriteCandidate]) async throws -> [WriteCandidate] {
        try await withThrowingTaskGroup(of: (Int, WriteCandidate).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask {
                    let uniqueInputArchiveFiles = candidate.getRomsWithFiles()
                        .filter { self.romWithFilesNeedsProcessing($0) }
                        .compactMap { $0.getInputFile() as? ArchiveFile }
                        .uniqued(by: { $0.getFilePath() })

                    let hashedArchiveFiles = try await self.mappableSemaphore.map(uniqueInputArchiveFiles) { archiveFile in
                        self.progressBar.incrementInProgress(1)
                        self.prefixedLogger.trace(
                            "\(dat.getName()): \(candidate.getName()): calculating checksums for: \(archiveFile)"
                        )
                        let childBar = self.progressBar.addChildBar(options: SingleBarOptions(
                            name: archiveFile.toString(),
                            total: archiveFile.getSize(),
                            progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
                        ))
                        defer { childBar.delete() }

                        let checksumBitmask = archiveFile.getChecksumBitmask()
                        let hashBitmask = checksumBitmask.isEmpty
                            ? ChecksumBitmask.crc32.rawValue
                            : checksumBitmask.rawValue
                        let hashedArchiveFile = try await self.fileFactory.archiveFileFrom(
                            archiveFile.getArchiveEntry(),
                            checksumBitmask: hashBitmask
                        ) { progress, _ in
                            childBar.setCompleted(progress)
                        }
                        self.progressBar.incrementCompleted(1)
                        return hashedArchiveFile
                    }

                    var filePathsToArchiveFiles: [String: ArchiveFile] = [:]
                    for archiveFile in hashedArchiveFiles {
                        filePathsToArchiveFiles[archiveFile.getFilePath()] = archiveFile
                    }

                    let hashedRomsWithFiles = candidate.getRomsWithFiles().map { romWithFiles in
                        guard self.romWithFilesNeedsProcessing(romWithFiles),
                              let hashedInputFile = filePathsToArchiveFiles[romWithFiles.getInputFile().getFilePath()]
                        else {
                            return romWithFiles
                        }

                        let hashedOutputFile = romWithFiles.getOutputFile().withProps(FileProps(
                            filePath: romWithFiles.getOutputFile().getFilePath(),
                            size: hashedInputFile.getSize(),
                            crc32: hashedInputFile.getCrc32(),
                            md5: hashedInputFile.getMd5(),
                            sha1: hashedInputFile.getSha1(),
                            sha256: hashedInputFile.getSha256()
                        ))
                        return romWithFiles.withInputFile(hashedInputFile).withOutputFile(hashedOutputFile)
                    }

                    return (index, candidate.withRomsWithFiles(hashedRomsWithFiles))
                }
            }

            var output = Array<WriteCandidate?>(repeating: nil, count: candidates.count)
            for try await (index, candidate) in group {
                output[index] = candidate
            }
            return output.compactMap { $0 }
        }
    }

    private func romWithFilesNeedsProcessing(_ romWithFiles: ROMWithFiles) -> Bool {
        guard let archiveFile = romWithFiles.getInputFile() as? ArchiveFile else { return false }
        return !archiveFile.equals(romWithFiles.getOutputFile())
    }
}

private extension Array {
    func uniqued<T: Hashable>(by selector: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(selector($0)).inserted }
    }

    func uniqued<T: Hashable>(by keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}
