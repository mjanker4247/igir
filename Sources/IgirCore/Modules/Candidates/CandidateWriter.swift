import Foundation
import IgirTorrentZip

/// Copy or move output ROM files, if applicable.
public final class CandidateWriter: Module {
    private static let outputPathsLock = NSLock()
    private static var outputPathsWritten: [String: any DAT] = [:]

    private let options: Options
    private let fileFactory: FileFactory
    private let candidateSemaphore: CandidateWriterSemaphore
    private let moveMutex: FileMoveMutex
    private var filesQueuedForDeletion: [WriteCandidate] = []

    public init(
        options: Options,
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        writerSemaphore: CandidateWriterSemaphore,
        moveMutex: FileMoveMutex
    ) {
        self.options = options
        self.fileFactory = fileFactory
        self.candidateSemaphore = writerSemaphore
        self.moveMutex = moveMutex
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateWriter.self))
    }

    /// Write and test candidates.
    public func write(dat: any DAT, candidates: [WriteCandidate]) async throws -> CandidateWriterResults {
        if candidates.isEmpty {
            return CandidateWriterResults(wrote: [], moved: [])
        }

        if !options.shouldWrite() && !options.shouldTest() {
            return CandidateWriterResults(wrote: candidates, moved: [])
        }

        var inputToOutputFiles = Set<String>()
        let writableCandidates = candidates
            .filter { $0.canWrite() }
            .map { candidate -> WriteCandidate in
                let nonDuplicateRomsWithFiles = candidate.getRomsWithFiles().filter { romWithFiles in
                    let inputToOutputFile = "\(romWithFiles.getInputFile().toString()) → \(romWithFiles.getOutputFile().toString())"
                    if inputToOutputFiles.contains(inputToOutputFile) { return false }
                    inputToOutputFiles.insert(inputToOutputFile)
                    return true
                }
                if nonDuplicateRomsWithFiles.count == candidate.getRomsWithFiles().count {
                    return candidate
                }
                return candidate.withRomsWithFiles(nonDuplicateRomsWithFiles)
            }
            .filter { !$0.getRomsWithFiles().isEmpty }

        prefixedLogger.trace(
            "\(dat.getName()): \(options.shouldWrite() ? "writing" : "testing") \(IntlUtil.toLocaleString(writableCandidates.count)) candidate\(writableCandidates.count == 1 ? "" : "s")"
        )

        if options.shouldTest() && !options.getOverwrite() {
            progressBar.setSymbol(ProgressBarSymbol.testing)
        } else {
            progressBar.setSymbol(ProgressBarSymbol.writing)
        }
        progressBar.resetProgress(writableCandidates.count)

        let candidateProtocols: [any WriteCandidateProtocol] = writableCandidates
        _ = try await candidateSemaphore.map(candidates: candidateProtocols) { (candidate: any WriteCandidateProtocol) -> Void in
            guard let writeCandidate = candidate as? WriteCandidate else { return }
            self.progressBar.incrementInProgress(1)
            self.prefixedLogger.trace(
                "\(dat.getName()): \(writeCandidate.getName()): \(self.options.shouldWrite() ? "writing" : "testing") candidate"
            )

            if self.options.shouldLink() {
                try await self.writeLink(dat: dat, candidate: writeCandidate)
            } else {
                try await self.writeZip(dat: dat, candidate: writeCandidate)
                try await self.writeRaw(dat: dat, candidate: writeCandidate)
            }

            self.prefixedLogger.trace(
                "\(dat.getName()): \(writeCandidate.getName()): done \(self.options.shouldWrite() ? "writing" : "testing") candidate"
            )
            self.progressBar.incrementCompleted(1)
        }

        prefixedLogger.trace(
            "\(dat.getName()): done \(options.shouldWrite() ? "writing" : "testing") \(IntlUtil.toLocaleString(writableCandidates.count)) candidate\(writableCandidates.count == 1 ? "" : "s")"
        )

        let writtenFilePaths = Set(
            writableCandidates.flatMap { $0.getRomsWithFiles().map { $0.getOutputFile().getFilePath() } }
        )
        let movedCandidates = filesQueuedForDeletion.filter { writeCandidate in
            writeCandidate.getRomsWithFiles().contains { !writtenFilePaths.contains($0.getInputFile().getFilePath()) }
        }

        return CandidateWriterResults(wrote: writableCandidates, moved: movedCandidates)
    }

    private static func ensureOutputDirExists(outputFilePath: String) async throws {
        let outputDir = (outputFilePath as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(outputDir)) {
            try await FsUtil.mkdir(outputDir, recursive: true)
        }
    }

    // MARK: - Zip writing

    private func writeZip(dat: any DAT, candidate: WriteCandidate) async throws {
        let inputToOutputZipEntries: [(File, ArchiveEntry<Zip>)] = candidate.getRomsWithFiles().compactMap { romWithFiles in
            guard let outputEntry = romWithFiles.getOutputFile() as? ArchiveEntry<Zip> else { return nil }
            return (romWithFiles.getInputFile(), outputEntry)
        }
        guard !inputToOutputZipEntries.isEmpty else { return }

        guard let outputZip = inputToOutputZipEntries[0].1.getArchive() as? Zip else { return }
        let childBar = progressBar.addChildBar(options: SingleBarOptions(
            name: outputZip.getFilePath(),
            total: inputToOutputZipEntries.reduce(0) { $0 + $1.1.getSize() },
            progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
        ))
        defer { childBar.delete() }

        let outputPath = outputZip.getFilePath()
        if await FsUtil.exists(outputPath) {
            if options.shouldWrite() && !options.getOverwrite() && !options.getOverwriteInvalid() {
                if Self.getOutputPathDat(outputPath) != nil {
                    prefixedLogger.warn(
                        "\(dat.getName()): \(candidate.getName()): \(outputPath): not overwriting existing zip file already written by '\(Self.getOutputPathDat(outputPath)?.getName() ?? "")'"
                    )
                } else {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(outputPath): not overwriting existing zip file")
                }
                return
            }

            if !options.shouldWrite() || options.getOverwriteInvalid() {
                let existingTest = try await testZipContents(
                    dat: dat, candidate: candidate, zipFilePath: outputPath,
                    expectedArchiveEntries: inputToOutputZipEntries.map(\.1), progressBar: childBar
                )
                if options.shouldWrite() && existingTest == nil {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(outputPath): not overwriting existing zip file, the existing zip is correct")
                    for (inputRomFile, _) in inputToOutputZipEntries {
                        enqueueFileDeletion(candidate: candidate, inputRomFile: inputRomFile)
                    }
                    return
                }
                if !options.shouldWrite(), let existingTest {
                    prefixedLogger.error("\(dat.getName()): \(candidate.getName()): \(outputPath): \(existingTest)")
                    return
                }
            }

            if options.shouldWrite(), Self.getOutputPathDat(outputPath) != nil {
                prefixedLogger.warn(
                    "\(dat.getName()): \(candidate.getName()): \(outputPath): overwriting existing zip file already written by '\(Self.getOutputPathDat(outputPath)?.getName() ?? "")'"
                )
            }
        }

        guard options.shouldWrite() else { return }

        Self.setOutputPathDat(outputPath, dat: dat)
        progressBar.setSymbol(ProgressBarSymbol.writing)

        var wasWritten = false
        for attempt in 0...options.getWriteRetry() {
            wasWritten = try await writeZipFile(
                dat: dat, candidate: candidate, outputZip: outputZip,
                inputToOutputZipEntries: inputToOutputZipEntries, progressBar: childBar
            )

            if wasWritten && !options.shouldTest() { break }

            if wasWritten && options.shouldTest() {
                let writtenTest = try await testZipContents(
                    dat: dat, candidate: candidate, zipFilePath: outputPath,
                    expectedArchiveEntries: inputToOutputZipEntries.map(\.1), progressBar: childBar
                )
                if writtenTest == nil { break }
                let message = "\(dat.getName()): \(candidate.getName()): \(outputPath): written zip \(writtenTest!)"
                if attempt < options.getWriteRetry() {
                    prefixedLogger.warn("\(message), retrying")
                } else {
                    prefixedLogger.error(message)
                    return
                }
            }
        }

        if wasWritten {
            for (inputRomFile, _) in inputToOutputZipEntries {
                enqueueFileDeletion(candidate: candidate, inputRomFile: inputRomFile)
            }
        }
    }

    private func testZipContents(
        dat: any DAT,
        candidate: WriteCandidate,
        zipFilePath: String,
        expectedArchiveEntries: [ArchiveEntry<Zip>],
        progressBar: ProgressBar
    ) async throws -> String? {
        prefixedLogger.trace("\(dat.getName()): \(candidate.getName()): \(zipFilePath): testing zip")

        let zipFile = Zip(zipFilePath)
        var expectedEntriesByPath: [String: ArchiveEntry<Zip>] = [:]
        for entry in expectedArchiveEntries {
            expectedEntriesByPath[entry.getEntryPath()] = entry
        }

        let checksumBitmask = expectedArchiveEntries.reduce(ChecksumBitmask.crc32.rawValue) { bitmask, entry in
            bitmask | entry.getChecksumBitmask().rawValue
        }

        let archiveEntries: [ArchiveEntry<Zip>]
        do {
            archiveEntries = try await fileFactory.entriesFromArchive(
                zipFile,
                checksumBitmask: checksumBitmask,
                cacheMode: .ignoreCachedValue,
                callback: { progress, _ in progressBar.setCompleted(progress) },
                shouldForceChecksumCalculation: true
            ) ?? []
        } catch {
            return "failed to get archive contents: \(error)"
        }

        var actualEntriesByPath: [String: ArchiveEntry<Zip>] = [:]
        for entry in archiveEntries {
            actualEntriesByPath[entry.getEntryPath()] = entry
        }

        if actualEntriesByPath.count != expectedEntriesByPath.count {
            return "has \(IntlUtil.toLocaleString(actualEntriesByPath.count)) files, expected \(IntlUtil.toLocaleString(expectedEntriesByPath.count))"
        }

        for (entryPath, expectedFile) in expectedEntriesByPath {
            guard let actualFile = actualEntriesByPath[entryPath] else {
                return "is missing the file \(entryPath)"
            }
            if let actualSha256 = actualFile.getSha256(), let expectedSha256 = expectedFile.getSha256(),
               actualSha256 != expectedSha256 {
                return "entry '\(entryPath)' has the SHA256 \(actualSha256), expected \(expectedSha256)"
            }
            if let actualSha1 = actualFile.getSha1(), let expectedSha1 = expectedFile.getSha1(),
               actualSha1 != expectedSha1 {
                return "entry '\(entryPath)' has the SHA1 \(actualSha1), expected \(expectedSha1)"
            }
            if let actualMd5 = actualFile.getMd5(), let expectedMd5 = expectedFile.getMd5(),
               actualMd5 != expectedMd5 {
                return "entry '\(entryPath)' has the MD5 \(actualMd5), expected \(expectedMd5)"
            }
            if let actualCrc32 = actualFile.getCrc32(), let expectedCrc32 = expectedFile.getCrc32(),
               actualCrc32 != expectedCrc32 {
                return "entry '\(entryPath)' has the CRC32 \(actualCrc32), expected \(expectedCrc32)"
            }
            if actualFile.getCrc32() != nil, expectedFile.getCrc32() != nil,
               actualFile.getSize() != expectedFile.getSize() {
                return "entry '\(entryPath)' has the file \(entryPath) of size \(IntlUtil.toLocaleString(actualFile.getSize()))B, expected \(IntlUtil.toLocaleString(expectedFile.getSize()))B"
            }
        }

        let tzValidationResult = try await fileFactory.tzValidationFrom(zipFile, cacheMode: .ignoreCachedValue)
        if options.getZipFormat() == .torrentZip, tzValidationResult != .validTorrentZip {
            return "is not a valid TorrentZip file"
        }
        if options.getZipFormat() == .rvzstd, tzValidationResult != .validRvZstd {
            return "is not a valid RVZSTD file"
        }

        prefixedLogger.trace("\(dat.getName()): \(candidate.getName()): \(zipFilePath): test passed")
        return nil
    }

    private func writeZipFile(
        dat: any DAT,
        candidate: WriteCandidate,
        outputZip: Zip,
        inputToOutputZipEntries: [(File, ArchiveEntry<Zip>)],
        progressBar: ProgressBar
    ) async throws -> Bool {
        let lockedFilePaths = options.shouldMove()
            ? Array(Set(inputToOutputZipEntries.map { $0.0.getFilePath() }))
            : []

        return try await moveMutex.runExclusiveForKeys(lockedFilePaths) {
            var movedInputToOutputZipEntries: [(File, ArchiveEntry<Zip>)] = []
            if self.options.shouldMove() {
                for (input, output) in inputToOutputZipEntries {
                    if let movedFilePath = await self.moveMutex.getMovedLocationUnsafe(filePath: input.getFilePath()) {
                        movedInputToOutputZipEntries.append((input.withFilePath(movedFilePath), output))
                    } else {
                        movedInputToOutputZipEntries.append((input, output))
                    }
                }
            } else {
                movedInputToOutputZipEntries = inputToOutputZipEntries
            }

            let logLines = movedInputToOutputZipEntries.map { input, output -> String in
                if input.getFilePath() == output.getFilePath() {
                    let rewrite = input.getExtractedFilePath() == output.getExtractedFilePath() ? "(rewriting)" : ""
                    return "  '\(input.getExtractedFilePath())' (\(FsUtil.sizeReadable(Int64(input.getSize())))) → '\(output.getExtractedFilePath())' \(rewrite)"
                }
                return "  '\(input.toString())' (\(FsUtil.sizeReadable(Int64(input.getSize())))) → '\(output.getExtractedFilePath())'"
            }
            prefixedLogger.info(
                "\(dat.getName()): \(candidate.getName()): creating zip archive '\(outputZip.getFilePath())' with the entr\(movedInputToOutputZipEntries.count == 1 ? "y" : "ies"):\n\(logLines.joined(separator: "\n"))"
            )

            do {
                try await Self.ensureOutputDirExists(outputFilePath: outputZip.getFilePath())
                let openLocks = max(await self.candidateSemaphore.openLocks(), 1)
                let compressorThreads = max(1, ProcessInfo.processInfo.processorCount / openLocks)
                guard let zipFormat = self.options.getZipFormat() else {
                    throw IgirException("zip format not configured")
                }
                try await outputZip.createArchive(
                    movedInputToOutputZipEntries,
                    zipFormat: zipFormat,
                    compressorThreads: compressorThreads,
                    callback: { progress, total in
                        progressBar.setCompleted(progress)
                        progressBar.setTotal(total)
                    }
                )
            } catch {
                prefixedLogger.error("\(dat.getName()): \(candidate.getName()): \(outputZip.getFilePath()): failed to create zip: \(error)")
                return false
            }

            prefixedLogger.trace(
                "\(dat.getName()): \(candidate.getName()): \(outputZip.getFilePath()): wrote \(IntlUtil.toLocaleString(inputToOutputZipEntries.count)) archive entr\(inputToOutputZipEntries.count == 1 ? "y" : "ies")"
            )
            return true
        }
    }

    // MARK: - Raw writing

    private func writeRaw(dat: any DAT, candidate: WriteCandidate) async throws {
        let inputToOutputEntries: [(File, File)] = candidate.getRomsWithFiles().compactMap { romWithFiles in
            guard !(romWithFiles.getOutputFile() is any ArchiveEntryProtocol) else { return nil }
            return (romWithFiles.getInputFile(), romWithFiles.getOutputFile())
        }
        guard !inputToOutputEntries.isEmpty else { return }

        let totalBytes = inputToOutputEntries.reduce(Int64(0)) { $0 + Int64($1.1.getSize()) }
        let hasArchiveInput = inputToOutputEntries.contains { $0.0 is ArchiveFile }
        prefixedLogger.trace(
            "\(dat.getName()): \(candidate.getName()): \(options.shouldMove() ? "moving" : "copying") \(FsUtil.sizeReadable(totalBytes)) of \(IntlUtil.toLocaleString(inputToOutputEntries.count)) \(hasArchiveInput ? "archive" : "raw") file\(inputToOutputEntries.count == 1 ? "" : "s")"
        )

        var grouped: [String: [(File, File)]] = [:]
        for pair in inputToOutputEntries {
            grouped[pair.0.getFilePath(), default: []].append(pair)
        }

        try await withThrowingTaskGroup(of: Void.self) { group in
            for groupedInputToOutput in grouped.values {
                group.addTask {
                    try await withThrowingTaskGroup(of: Void.self) { inner in
                        for (inputRomFile, outputRomFile) in groupedInputToOutput {
                            inner.addTask {
                                try await self.writeRawSingle(
                                    dat: dat, candidate: candidate,
                                    inputRomFile: inputRomFile, outputRomFile: outputRomFile
                                )
                            }
                        }
                        try await inner.waitForAll()
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    private func writeRawSingle(
        dat: any DAT,
        candidate: WriteCandidate,
        inputRomFile: File,
        outputRomFile: File
    ) async throws {
        if options.shouldWrite(), outputRomFile.equals(inputRomFile) {
            var wasMoved = false
            if options.shouldMove(), !(inputRomFile is ZeroSizeFile) {
                wasMoved = try await moveMutex.moveFile(inputFilePath: inputRomFile.getFilePath()) { movedInputPath in
                    (movedInputPath != nil, movedInputPath ?? inputRomFile.getFilePath())
                }
            }
            if !wasMoved {
                prefixedLogger.debug(
                    "\(dat.getName()): \(candidate.getName()): \(outputRomFile.toString()): input and output files are the same, skipping"
                )
                return
            }
        }

        let outputFilePath = outputRomFile.getFilePath()
        let childBar = progressBar.addChildBar(options: SingleBarOptions(
            name: outputFilePath,
            total: outputRomFile.getSize() > 0 ? outputRomFile.getSize() : inputRomFile.getSize(),
            progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
        ))
        defer { childBar.delete() }

        if await FsUtil.exists(outputFilePath) {
            if options.shouldWrite() && !options.getOverwrite() && !options.getOverwriteInvalid() {
                if Self.getOutputPathDat(outputFilePath) != nil {
                    prefixedLogger.warn(
                        "\(dat.getName()): \(candidate.getName()): \(outputFilePath): not overwriting existing file already written by '\(Self.getOutputPathDat(outputFilePath)?.getName() ?? "")'"
                    )
                } else {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(outputFilePath): not overwriting existing file")
                }
                return
            }

            if !options.shouldWrite() || options.getOverwriteInvalid() {
                let existingTest = try await testWrittenRaw(
                    dat: dat, candidate: candidate, outputFilePath: outputFilePath,
                    expectedFile: outputRomFile, progressBar: childBar
                )
                if options.shouldWrite() && existingTest == nil {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(outputFilePath): not overwriting existing file, the existing file is correct")
                    enqueueFileDeletion(candidate: candidate, inputRomFile: inputRomFile)
                    return
                }
                if !options.shouldWrite(), let existingTest {
                    prefixedLogger.error("\(dat.getName()): \(candidate.getName()): \(outputFilePath): \(existingTest)")
                    return
                }
            }

            if options.shouldWrite(), Self.getOutputPathDat(outputFilePath) != nil {
                prefixedLogger.warn(
                    "\(dat.getName()): \(candidate.getName()): \(outputFilePath): overwriting existing file already written by '\(Self.getOutputPathDat(outputFilePath)?.getName() ?? "")'"
                )
            }
        }

        guard options.shouldWrite() else { return }

        Self.setOutputPathDat(outputFilePath, dat: dat)
        progressBar.setSymbol(ProgressBarSymbol.writing)

        var written: MoveResult?
        for attempt in 0...options.getWriteRetry() {
            if options.shouldMove() {
                written = try await moveRawFile(
                    dat: dat, candidate: candidate, inputRomFile: inputRomFile,
                    outputFilePath: outputFilePath, progressBar: childBar
                )
            } else {
                written = try await copyRawFile(
                    dat: dat, candidate: candidate, inputRomFile: inputRomFile,
                    outputFilePath: outputFilePath, progressBar: childBar
                )
            }

            if written != nil && !options.shouldTest() { break }

            if written == .copied && options.shouldTest() {
                let writtenTest = try await testWrittenRaw(
                    dat: dat, candidate: candidate, outputFilePath: outputFilePath,
                    expectedFile: outputRomFile, progressBar: childBar
                )
                if writtenTest == nil { break }
                let message = "\(dat.getName()): \(candidate.getName()): \(outputFilePath): written file \(writtenTest!)"
                if attempt < options.getWriteRetry() {
                    prefixedLogger.warn("\(message), retrying")
                } else {
                    prefixedLogger.error(message)
                    return
                }
            }
            if written == .renamed && options.shouldTest() { break }
        }

        if written != nil {
            enqueueFileDeletion(candidate: candidate, inputRomFile: inputRomFile)
        }
    }

    private func moveRawFile(
        dat: any DAT,
        candidate: WriteCandidate,
        inputRomFile: File,
        outputFilePath: String,
        progressBar: ProgressBar
    ) async throws -> MoveResult? {
        if inputRomFile is ZeroSizeFile {
            return try await copyRawFile(
                dat: dat, candidate: candidate, inputRomFile: inputRomFile,
                outputFilePath: outputFilePath, progressBar: progressBar
            )
        }

        return try await moveMutex.moveFile(inputFilePath: inputRomFile.getFilePath()) { movedInputPath in
            if let movedInputPath {
                if movedInputPath == outputFilePath {
                    return (MoveResult.renamed, nil)
                }
                let copyResult = try await self.copyRawFile(
                    dat: dat, candidate: candidate,
                    inputRomFile: inputRomFile.withFilePath(movedInputPath),
                    outputFilePath: outputFilePath, progressBar: progressBar
                )
                return (copyResult, nil)
            }

            if inputRomFile is ArchiveEntryProtocol || inputRomFile.getFileHeader() != nil || inputRomFile.getPatch() != nil {
                let copyResult = try await self.copyRawFile(
                    dat: dat, candidate: candidate, inputRomFile: inputRomFile,
                    outputFilePath: outputFilePath, progressBar: progressBar
                )
                return (copyResult, nil)
            }

            prefixedLogger.info(
                "\(dat.getName()): \(candidate.getName()): moving file '\(inputRomFile.toString())' (\(FsUtil.sizeReadable(Int64(inputRomFile.getSize())))) → '\(outputFilePath)'"
            )

            do {
                try await Self.ensureOutputDirExists(outputFilePath: outputFilePath)
                let moveResult = try await FsUtil.mv(
                    oldPath: inputRomFile.getFilePath(),
                    newPath: outputFilePath,
                    callback: { progress, _ in progressBar.setCompleted(progress) }
                )
                return (moveResult, outputFilePath)
            } catch {
                prefixedLogger.error(
                    "\(dat.getName()): \(candidate.getName()): failed to move file '\(inputRomFile.toString())' → '\(outputFilePath)': \(error)"
                )
                if (error as NSError).domain == NSPOSIXErrorDomain && (error as NSError).code == ENOSPC {
                    throw error
                }
                return (nil, nil)
            }
        }
    }

    private func copyRawFile(
        dat: any DAT,
        candidate: WriteCandidate,
        inputRomFile: File,
        outputFilePath: String,
        progressBar: ProgressBar
    ) async throws -> MoveResult? {
        let action = inputRomFile is ArchiveEntryProtocol ? "extracting" : "copying"
        prefixedLogger.info(
            "\(dat.getName()): \(candidate.getName()): \(action) file '\(inputRomFile.toString())' (\(FsUtil.sizeReadable(Int64(inputRomFile.getSize())))) → '\(outputFilePath)'"
        )

        do {
            try await Self.ensureOutputDirExists(outputFilePath: outputFilePath)
            let tempRawFile = try await FsUtil.mktemp(prefix: outputFilePath)
            try await extractInputToFile(inputRomFile, tempRawFile) { progress, _ in progressBar.setCompleted(progress) }
            _ = try await FsUtil.mv(oldPath: tempRawFile, newPath: outputFilePath)
            return .copied
        } catch {
            prefixedLogger.error(
                "\(dat.getName()): \(candidate.getName()): failed to \(action) file '\(inputRomFile.toString())' → '\(outputFilePath)': \(error)"
            )
            if (error as NSError).domain == NSPOSIXErrorDomain && (error as NSError).code == ENOSPC {
                throw error
            }
            return nil
        }
    }

    private func extractInputToFile(_ inputRomFile: File, _ destinationPath: String, callback: FsReadCallback?) async throws {
        if inputRomFile.getPaddings().isEmpty && inputRomFile.getFileHeader() == nil && inputRomFile.getPatch() == nil {
            try await inputRomFile.extractToFile(destinationPath, callback: callback)
        } else {
            try await inputRomFile.extractAndTransformToFile(destinationPath, callback: callback)
        }
    }

    private func testWrittenRaw(
        dat: any DAT,
        candidate: WriteCandidate,
        outputFilePath: String,
        expectedFile: File,
        progressBar: ProgressBar? = nil
    ) async throws -> String? {
        prefixedLogger.trace("\(dat.getName()): \(candidate.getName()): \(outputFilePath): testing raw file")

        let actualFile: File
        do {
            actualFile = try await fileFactory.fileFrom(
                outputFilePath,
                checksumBitmask: expectedFile.getChecksumBitmask().rawValue,
                callback: { progress, _ in progressBar?.setCompleted(progress) },
                cacheMode: .ignoreCachedValue
            )
        } catch {
            return "failed to parse: \(error)"
        }

        if let actualSha256 = actualFile.getSha256(), let expectedSha256 = expectedFile.getSha256(),
           actualSha256 != expectedSha256 {
            return "has the SHA256 \(actualSha256), expected \(expectedSha256)"
        }
        if let actualSha1 = actualFile.getSha1(), let expectedSha1 = expectedFile.getSha1(),
           actualSha1 != expectedSha1 {
            return "has the SHA1 \(actualSha1), expected \(expectedSha1)"
        }
        if let actualMd5 = actualFile.getMd5(), let expectedMd5 = expectedFile.getMd5(),
           actualMd5 != expectedMd5 {
            return "has the MD5 \(actualMd5), expected \(expectedMd5)"
        }
        if let actualCrc32 = actualFile.getCrc32(), let expectedCrc32 = expectedFile.getCrc32(),
           actualCrc32 != expectedCrc32 {
            return "has the CRC32 \(actualCrc32), expected \(expectedCrc32)"
        }
        if actualFile.getCrc32() != nil, actualFile.getSize() != expectedFile.getSize() {
            return "is of size \(IntlUtil.toLocaleString(actualFile.getSize()))B, expected \(IntlUtil.toLocaleString(expectedFile.getSize()))B"
        }

        prefixedLogger.trace("\(dat.getName()): \(candidate.getName()): \(outputFilePath): test passed")
        return nil
    }

    private func enqueueFileDeletion(candidate: WriteCandidate, inputRomFile: File) {
        guard options.shouldMove(), !(inputRomFile is ZeroSizeFile) else { return }
        filesQueuedForDeletion.append(candidate)
    }

    // MARK: - Link writing

    private func writeLink(dat: any DAT, candidate: WriteCandidate) async throws {
        for romWithFiles in candidate.getRomsWithFiles() {
            try await writeLinkSingle(
                dat: dat, candidate: candidate,
                inputRomFile: romWithFiles.getInputFile(),
                outputRomFile: romWithFiles.getOutputFile()
            )
        }
    }

    private func writeLinkSingle(
        dat: any DAT,
        candidate: WriteCandidate,
        inputRomFile: File,
        outputRomFile: File
    ) async throws {
        if outputRomFile.equals(inputRomFile) {
            prefixedLogger.debug(
                "\(dat.getName()): \(candidate.getName()): \(outputRomFile.toString()): input and output files are the same, skipping"
            )
            return
        }

        let linkPath = outputRomFile.getFilePath()
        var targetPath = inputRomFile.getFilePath()
        if options.getLinkMode() == .symlink, options.getSymlinkRelative() {
            try await Self.ensureOutputDirExists(outputFilePath: linkPath)
            targetPath = try await FsUtil.symlinkRelativePath(target: targetPath, link: linkPath)
        }

        if await FsUtil.exists(linkPath) {
            if options.shouldWrite() && !options.getOverwrite() && !options.getOverwriteInvalid() {
                if Self.getOutputPathDat(linkPath) != nil {
                    prefixedLogger.warn(
                        "\(dat.getName()): \(candidate.getName()): \(linkPath): not overwriting existing file already written by '\(Self.getOutputPathDat(linkPath)?.getName() ?? "")'"
                    )
                } else {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(linkPath): not overwriting existing file")
                }
                return
            }

            if !options.shouldWrite() || options.getOverwriteInvalid() {
                let existingTest: String?
                switch options.getLinkMode() {
                case .symlink:
                    existingTest = try await Self.testWrittenSymlink(linkPath: linkPath, expectedTargetPath: targetPath)
                case .hardlink:
                    existingTest = try await Self.testWrittenHardlink(linkPath: linkPath, inputRomPath: inputRomFile.getFilePath())
                default:
                    existingTest = try await testWrittenRaw(dat: dat, candidate: candidate, outputFilePath: linkPath, expectedFile: outputRomFile)
                }
                if options.shouldWrite() && existingTest == nil {
                    prefixedLogger.debug("\(dat.getName()): \(candidate.getName()): \(linkPath): not overwriting existing link, the existing link is correct")
                    return
                }
                if !options.shouldWrite(), let existingTest {
                    prefixedLogger.error("\(dat.getName()): \(candidate.getName()): \(linkPath): \(existingTest)")
                    return
                }
            }

            if options.shouldWrite(), Self.getOutputPathDat(linkPath) != nil {
                prefixedLogger.warn(
                    "\(dat.getName()): \(candidate.getName()): \(linkPath): overwriting existing zip file already written by '\(Self.getOutputPathDat(linkPath)?.getName() ?? "")'"
                )
            }
        }

        guard options.shouldWrite() else { return }

        Self.setOutputPathDat(linkPath, dat: dat)
        progressBar.setSymbol(ProgressBarSymbol.writing)

        for attempt in 0...options.getWriteRetry() {
            let wasWritten = try await writeRawLink(dat: dat, candidate: candidate, targetPath: targetPath, linkPath: linkPath)

            if wasWritten && !options.shouldTest() { break }

            if wasWritten && options.shouldTest() {
                let writtenTest: String?
                switch options.getLinkMode() {
                case .symlink:
                    writtenTest = try await Self.testWrittenSymlink(linkPath: linkPath, expectedTargetPath: targetPath)
                case .hardlink:
                    writtenTest = try await Self.testWrittenHardlink(linkPath: linkPath, inputRomPath: inputRomFile.getFilePath())
                default:
                    writtenTest = try await testWrittenRaw(dat: dat, candidate: candidate, outputFilePath: linkPath, expectedFile: outputRomFile)
                }
                if writtenTest == nil { break }
                let message = "\(dat.getName()): \(candidate.getName()) \(linkPath): written link \(writtenTest!)"
                if attempt < options.getWriteRetry() {
                    prefixedLogger.warn("\(message), retrying")
                } else {
                    prefixedLogger.error(message)
                    return
                }
            }
        }
    }

    private func writeRawLink(
        dat: any DAT,
        candidate: WriteCandidate,
        targetPath: String,
        linkPath: String
    ) async throws -> Bool {
        do {
            try await Self.ensureOutputDirExists(outputFilePath: linkPath)
            switch options.getLinkMode() {
            case .symlink:
                prefixedLogger.info("\(dat.getName()): \(candidate.getName()): creating symlink '\(targetPath)' → '\(linkPath)'")
                try await FsUtil.symlink(target: targetPath, link: linkPath)
            case .hardlink:
                prefixedLogger.info("\(dat.getName()): \(candidate.getName()): creating hard link '\(targetPath)' → '\(linkPath)'")
                try await FsUtil.hardlink(target: targetPath, link: linkPath)
            default:
                prefixedLogger.info("\(dat.getName()): \(candidate.getName()): creating reflink '\(targetPath)' → '\(linkPath)'")
                try await FsUtil.reflink(src: targetPath, dest: linkPath)
            }
            return true
        } catch {
            prefixedLogger.error("\(dat.getName()): \(candidate.getName()): \(linkPath): failed to link from \(targetPath): \(error)")
            return false
        }
    }

    private static func testWrittenSymlink(linkPath: String, expectedTargetPath: String) async throws -> String? {
        if !(await FsUtil.exists(linkPath)) { return "doesn't exist" }
        if !(await FsUtil.isSymlink(linkPath)) { return "is not a symlink" }

        let existingSourcePath = try await FsUtil.readlink(linkPath)
        if (existingSourcePath as NSString).standardizingPath != (expectedTargetPath as NSString).standardizingPath {
            return "has the target path '\(existingSourcePath)', expected '\(expectedTargetPath)'"
        }
        if !(await FsUtil.exists(try await FsUtil.readlinkResolved(link: linkPath))) {
            return "has the target path '\(existingSourcePath)' which doesn't exist"
        }
        return nil
    }

    private static func testWrittenHardlink(linkPath: String, inputRomPath: String) async throws -> String? {
        if !(await FsUtil.exists(linkPath)) { return "doesn't exist" }
        let targetInode = try await FsUtil.inode(linkPath)
        let sourceInode = try await FsUtil.inode(inputRomPath)
        if targetInode != sourceInode {
            return "references a different file than '\(inputRomPath)'"
        }
        return nil
    }

    private static func getOutputPathDat(_ path: String) -> (any DAT)? {
        outputPathsLock.lock()
        defer { outputPathsLock.unlock() }
        return outputPathsWritten[path]
    }

    private static func setOutputPathDat(_ path: String, dat: any DAT) {
        outputPathsLock.lock()
        defer { outputPathsLock.unlock() }
        outputPathsWritten[path] = dat
    }
}
