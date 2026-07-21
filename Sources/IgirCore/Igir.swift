import Algorithms
import Foundation

/// The main class that coordinates file scanning, processing, and writing.
public final class Igir {
    private let options: Options
    private let multiBar: MultiBar

    public init(options: Options) {
        self.options = options
        self.multiBar = MultiBar.create()
    }

    public func main() async throws {
        Temp.setTempDir(options.getTempDir())

        if options.shouldLink(), options.getLinkMode() == .symlink,
           ProcessInfo.processInfo.operatingSystemVersionString.contains("Windows") {
            logger.trace("checking Windows for symlink permissions")
            if !(await FsUtil.canSymlink(dirPath: Temp.getTempDir())) {
                throw IgirException(
                    "\(PackageInfo.name) does not have permissions to create symlinks, please try running as administrator"
                )
            }
            logger.trace("Windows has symlink permissions")
        }

        if options.shouldLink(), options.getLinkMode() == .hardlink {
            let outputDirRoot = options.getOutputDirRoot()
            if !(await FsUtil.canHardlink(dirPath: outputDirRoot)) {
                throw IgirException("the filesystem that '\(outputDirRoot)' is on does not support hard-linking")
            }
        }

        let fileCache = FileCache()
        if options.getDisableCache() {
            logger.trace("disabling the file cache")
            fileCache.disable()
        } else if let cachePath = try await getCachePath(),
                  ProcessInfo.processInfo.environment["IGIR_TEST"] != "1" {
            if await FsUtil.exists(cachePath) {
                logger.trace("loading the existing file cache at '\(cachePath)'")
            } else {
                logger.trace("creating a new file cache at '\(cachePath)'")
            }
            try await fileCache.loadFile(cachePath)
        } else {
            logger.trace("not using a file for the file cache")
        }

        let fileFactory = FileFactory(fileCache: fileCache)
        let readerSemaphore = MappableSemaphore(threads: options.getReaderThreads())
        let writerSemaphore = CandidateWriterSemaphore(threads: options.getWriterThreads())
        let moveMutex = FileMoveMutex(maxLocks: options.getReaderThreads() * 100)

        var dats = try await processDatScanner(fileFactory: fileFactory, readableSemaphore: readerSemaphore)
        let indexedRoms = try await processRomScanner(
            dats: dats,
            fileFactory: fileFactory,
            readerSemaphore: readerSemaphore,
            checksumBitmask: determineScanningBitmask(dats: dats),
            shouldChecksumArchives: determineScanningChecksumArchives(dats: dats)
        )
        let roms = indexedRoms.getFiles()
        let patches = try await processPatchScanner(fileFactory: fileFactory, readerSemaphore: readerSemaphore)

        let datProcessProgressBar = multiBar.addSingleBar(
            name: "Processing DATs",
            symbol: ProgressBarSymbol.none,
            total: dats.count,
            progressBarSizeMultiplier: 2
        )
        if dats.isEmpty {
            dats = try await DatGameInferrer(options: options, progressBar: datProcessProgressBar).infer(romFiles: roms)
            datProcessProgressBar.setTotal(dats.count)
        }
        if dats.count <= 1 {
            datProcessProgressBar.delete()
        }

        let datResults = DatProcessResults()

        logger.trace("processing \(IntlUtil.toLocaleString(dats.count)) DAT\(dats.count == 1 ? "" : "s")")

        try await AsyncUtil.eachLimit(dats, limit: options.getDatThreads()) { dat in
            datProcessProgressBar.incrementInProgress(1)

            let progressBar = self.multiBar.addSingleBar(
                name: dat.getDisplayName(),
                symbol: ProgressBarSymbol.waiting,
                total: dat.getParents().count
            )
            let processedDat = self.processDat(progressBar: progressBar, dat: dat)

            let candidates = try await self.generateCandidates(
                progressBar: progressBar,
                fileFactory: fileFactory,
                readerSemaphore: readerSemaphore,
                dat: processedDat,
                indexedRoms: indexedRoms,
                patches: patches
            )

            var localExclude: [File] = []
            for candidate in candidates {
                for rwf in candidate.getRomsWithFiles() where !rwf.getInputFile().getCanBeCandidateInput() {
                    localExclude.append(rwf.getOutputFile())
                }
            }
            let localOutputDirs = self.getCandidateOutputDirs(dat: processedDat, candidates: candidates)

            let writerResults = try await CandidateWriter(
                options: self.options,
                progressBar: progressBar,
                fileFactory: fileFactory,
                writerSemaphore: writerSemaphore,
                moveMutex: moveMutex
            ).write(dat: processedDat, candidates: candidates)

            let playlistPaths = try await PlaylistCreator(options: self.options, progressBar: progressBar)
                .write(dat: processedDat, candidates: candidates)
            for filePath in playlistPaths {
                localExclude.append(try await File.fileOf(FileProps(filePath: filePath)))
            }

            let dir2DatPath = try await Dir2DatCreator(options: self.options, progressBar: progressBar)
                .create(dat: processedDat, candidates: candidates)
            if let dir2DatPath {
                localExclude.append(try await File.fileOf(FileProps(filePath: dir2DatPath)))
            }

            let fixdatPath = try await FixdatCreator(options: self.options, progressBar: progressBar)
                .create(originalDat: processedDat, candidates: candidates)
            if let fixdatPath {
                localExclude.append(try await File.fileOf(FileProps(filePath: fixdatPath)))
            }

            let datStatus = StatusGenerator(options: self.options, progressBar: progressBar)
                .generate(dat: processedDat, candidates: candidates)

            datResults.merge(
                excludeFiles: localExclude,
                outputDirs: localOutputDirs,
                writerResults: writerResults,
                datStatus: datStatus
            )

            var finishLines = [datStatus.toConsole(options: self.options)]
            if let dir2DatPath { finishLines.append("dir2dat: \(dir2DatPath)") }
            if let fixdatPath { finishLines.append("Fixdat: \(fixdatPath)") }
            let finishText = finishLines.filter { !$0.isEmpty }.joined(separator: "\n")

            progressBar.finish(finishText)

            if !candidates.isEmpty || self.options.shouldDir2Dat() || self.options.shouldFixdat() {
                progressBar.freeze()
            } else {
                progressBar.delete()
            }

            logger.trace("done processing DAT")
            datProcessProgressBar.incrementCompleted(1)
        }

        let candidateWriterResults = datResults.writerResults
        let filesToExcludeFromCleaning = datResults.filesToExclude
        let romOutputDirs = datResults.romOutputDirs
        let datsStatuses = datResults.datsStatuses

        logger.trace("done processing \(IntlUtil.toLocaleString(dats.count)) DAT\(dats.count == 1 ? "" : "s")")
        datProcessProgressBar.finishWithItems(count: dats.count, noun: "DAT", verb: "processed")
        datProcessProgressBar.delete()

        let writtenOutputFiles = candidateWriterResults.wrote.flatMap { wc in
            wc.getRomsWithFiles().map { $0.getOutputFile() }
        }

        try await deleteMovedRoms(
            indexedRoms: indexedRoms,
            movedWriteCandidates: candidateWriterResults.moved,
            writtenFilesToExclude: writtenOutputFiles
        )

        let cleanedOutputFiles = try await processOutputCleaner(
            dirsToClean: romOutputDirs,
            writtenFilesToExclude: writtenOutputFiles + filesToExcludeFromCleaning
        )

        try await processReportGenerator(
            scannedRomFiles: roms,
            cleanedOutputFiles: cleanedOutputFiles,
            datsStatuses: datsStatuses
        )

        IgirTimer.cancelAll()
    }

    private func getCachePath() async throws -> String? {
        let defaultFileName = "\(PackageInfo.name).cache"

        var cachePath = options.getCachePath()
        if let initialCachePath = cachePath, await FsUtil.isDirectory(initialCachePath) {
            cachePath = (initialCachePath as NSString).appendingPathComponent(defaultFileName)
            logger.warn("A directory was provided for the cache path instead of a file, using '\(cachePath!)' instead")
        }
        if let cachePath, await FsUtil.isWritable(cachePath) {
            return cachePath
        }
        if options.getCachePath() != nil {
            logger.warn("Provided cache path isn't writable, using the default path")
        }

        let tmp = NSTemporaryDirectory()
        let candidates = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(defaultFileName).path,
            FileManager.default.currentDirectoryPath + "/" + defaultFileName,
        ].filter { !$0.isEmpty && !$0.hasPrefix(tmp) }
        let uniqueCandidates = Array(candidates.uniqued())

        for path in uniqueCandidates where await FsUtil.exists(path) { return path }
        for path in uniqueCandidates where await FsUtil.isWritable(path) { return path }
        return nil
    }

    private func processDatScanner(
        fileFactory: FileFactory,
        readableSemaphore: MappableSemaphore
    ) async throws -> [DAT] {
        if options.shouldDir2Dat() { return [] }
        if !options.usingDats() {
            logger.warn("No DAT files provided, consider using some for the best results!")
            return []
        }

        let progressBar = multiBar.addSingleBar(name: "Scanning for DATs")
        var dats = try await DatScanner(
            options: options,
            progressBar: progressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readableSemaphore
        ).scan()
        if dats.isEmpty { throw IgirException("No valid DAT files found!") }

        if dats.count == 1 {
            if options.getDirDatName() {
                logger.warn("--dir-dat-name is most helpful when processing multiple DATs, only one DAT was found")
            }
            if options.getDirDatDescription() {
                logger.warn("--dir-dat-description is most helpful when processing multiple DATs, only one DAT was found")
            }
        }

        if options.getDatCombine() {
            progressBar.resetProgress(1)
            dats = [DatCombiner(progressBar: progressBar).combine(dats)]
        }

        progressBar.finishWithItems(
            count: dats.count,
            noun: "DAT",
            verb: options.getDatCombine() ? "combined" : "found"
        )
        progressBar.freeze()
        return dats
    }

    private func determineScanningBitmask(dats: [DAT]) -> Int {
        let minimumChecksum = options.getInputChecksumMin()?.rawValue ?? ChecksumBitmask.none.rawValue
        let maximumChecksum = options.getInputChecksumMax()?.rawValue ?? ChecksumBitmask.sha1.rawValue
        var matchChecksum = minimumChecksum

        if options.getPatchFileCount() > 0, matchChecksum & ChecksumBitmask.crc32.rawValue == 0 {
            matchChecksum |= ChecksumBitmask.crc32.rawValue
            logger.trace("using patch files, enabling CRC32 file checksums")
        }

        if options.shouldDir2Dat() {
            for bitmask in ChecksumBitmask.all.map(\.rawValue) where bitmask >= minimumChecksum && bitmask <= maximumChecksum {
                if matchChecksum & bitmask == 0 {
                    matchChecksum |= bitmask
                    logger.trace("generating a dir2dat, enabling \(ChecksumBitmask(rawValue: bitmask).name ?? "") file checksums")
                }
            }
        }

        if dats.isEmpty {
            for bitmask in ChecksumBitmask.all.map(\.rawValue) where bitmask >= minimumChecksum && bitmask <= maximumChecksum {
                if matchChecksum & bitmask == 0 {
                    matchChecksum |= bitmask
                    logger.trace("no DATs provided, enabling \(ChecksumBitmask(rawValue: bitmask).name ?? "") file checksums")
                }
            }
        }

        for dat in dats {
            let datMinimumRomBitmask = dat.getRequiredRomChecksumBitmask().rawValue
            for bitmask in ChecksumBitmask.all.map(\.rawValue)
            where bitmask >= minimumChecksum && bitmask <= maximumChecksum
                && matchChecksum & bitmask == 0
                && datMinimumRomBitmask & bitmask != 0 {
                matchChecksum |= bitmask
                logger.trace("\(dat.getName()): needs \(ChecksumBitmask(rawValue: bitmask).name ?? "") file checksums for ROMs, enabling")
            }

            if options.getExcludeDisks() { continue }
            let datMinimumDiskBitmask = dat.getRequiredDiskChecksumBitmask().rawValue
            for bitmask in ChecksumBitmask.all.map(\.rawValue)
            where bitmask >= minimumChecksum && bitmask <= maximumChecksum
                && matchChecksum & bitmask == 0
                && datMinimumDiskBitmask & bitmask != 0 {
                matchChecksum |= bitmask
                logger.trace("\(dat.getName()): needs \(ChecksumBitmask(rawValue: bitmask).name ?? "") file checksums for disks, enabling")
            }
        }

        if matchChecksum == ChecksumBitmask.none.rawValue {
            matchChecksum |= ChecksumBitmask.crc32.rawValue
            logger.trace("at least one checksum algorithm is required, enabling CRC32 file checksums")
        }
        return matchChecksum
    }

    private func determineScanningChecksumArchives(dats: [DAT]) -> Bool {
        switch options.getInputChecksumArchives() {
        case .some(.never): return false
        case .some(.always): return true
        case .some(.auto), .none:
            return dats.contains { dat in
                dat.isMame() && dat.getGames().contains { game in
                    game.getRoms().contains { rom in
                        let isArchive = FileFactory.isExtensionArchive(rom.getName())
                        if isArchive {
                            logger.trace("\(dat.getName()): contains archives, enabling checksum calculation of raw archive contents")
                        }
                        return isArchive
                    }
                }
            }
        }
    }

    private func processRomScanner(
        dats: [DAT],
        fileFactory: FileFactory,
        readerSemaphore: MappableSemaphore,
        checksumBitmask: Int,
        shouldChecksumArchives: Bool
    ) async throws -> IndexedFiles {
        let romProgressBar = multiBar.addSingleBar(name: "Scanning for ROMs")
        let rawRomFiles = try await RomScanner(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).scan(checksumBitmask: checksumBitmask, shouldChecksumArchives: shouldChecksumArchives)

        if dats.contains(where: { !$0.isMame() }) {
            let chds = rawRomFiles.compactMap { ($0 as? any ArchiveEntryProtocol)?.getArchive() }.compactMap { $0 as? Chd }
            for chd in chds {
                let info = try await chd.getInfo()
                if info.type.lowercased().contains("cd") {
                    logger.warn("\(chd.getFilePath()): quick checksumming will not process .cue/.bin files in CD-ROM CHDs!")
                    break
                }
            }
        }

        let romScannerProgressBarName = romProgressBar.getName()
        romProgressBar.setName("Detecting ROM headers")
        let romFilesWithHeaders = try await RomHeaderProcessor(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).process(rawRomFiles)

        romProgressBar.setName("Detecting ROM trimming")
        let romFilesWithTrimming = try await RomTrimProcessor(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).process(romFilesWithHeaders)

        romProgressBar.setName("Indexing ROMs")
        let indexedRomFiles = RomIndexer(options: options, progressBar: romProgressBar).index(romFilesWithTrimming)

        romProgressBar.setName(romScannerProgressBarName ?? "")
        romProgressBar.finishWithItems(count: romFilesWithTrimming.count, noun: "file", verb: "found")
        romProgressBar.freeze()
        return indexedRomFiles
    }

    private func processPatchScanner(
        fileFactory: FileFactory,
        readerSemaphore: MappableSemaphore
    ) async throws -> [Patch] {
        guard options.getPatchFileCount() > 0 else { return [] }

        let progressBar = multiBar.addSingleBar(name: "Scanning for patches")
        let patches = try await PatchScanner(
            options: options,
            progressBar: progressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).scan()
        progressBar.finishWithItems(count: patches.count, noun: "patch", verb: "found")
        progressBar.freeze()
        return patches
    }

    private func processDat(progressBar: ProgressBar, dat: DAT) -> DAT {
        [
            { DatParentInferrer(options: self.options, progressBar: progressBar).infer($0) },
            { DatMergerSplitter(options: self.options, progressBar: progressBar).merge($0) },
            { DatDiscMerger(options: self.options, progressBar: progressBar).merge($0) },
            { DatFilter(options: self.options, progressBar: progressBar).filter($0) },
            { DatPreferer(options: self.options, progressBar: progressBar).prefer($0) },
        ].reduce(dat) { current, fn in fn(current) }
    }

    private func generateCandidates(
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        readerSemaphore: MappableSemaphore,
        dat: DAT,
        indexedRoms: IndexedFiles,
        patches: [Patch]
    ) async throws -> [WriteCandidate] {
        var candidates: [WriteCandidate] = []

        candidates = try await CandidateGenerator(
            options: options, progressBar: progressBar, fileFactory: fileFactory, readerSemaphore: readerSemaphore
        ).generate(dat: dat, indexedFiles: indexedRoms)

        candidates = CandidatePatchGenerator(options: options, progressBar: progressBar)
            .generate(dat: dat, candidates: candidates, patches: patches)

        candidates = try await CandidateExtensionCorrector(
            options: options, progressBar: progressBar, fileFactory: fileFactory, readerSemaphore: readerSemaphore
        ).correct(dat: dat, candidates: candidates)

        candidates = try await CandidateArchiveFileHasher(
            options: options, progressBar: progressBar, fileFactory: fileFactory, mappableSemaphore: readerSemaphore
        ).hash(dat: dat, candidates: candidates)

        candidates = try await CandidatePostProcessor(options: options, progressBar: progressBar)
            .process(dat: dat, candidates: candidates)

        let invalid = await CandidateValidator(options: options, progressBar: progressBar)
            .validate(dat: dat, candidates: candidates)
        if !invalid.isEmpty { return [] }

        _ = await CandidateMergeSplitValidator(options: options, progressBar: progressBar)
            .validate(dat: dat, candidates: candidates)

        return await CandidateCombiner(options: options, progressBar: progressBar)
            .combine(dat: dat, candidates: candidates)
    }

    private func getCandidateOutputDirs(dat: DAT, candidates: [WriteCandidate]) -> [String] {
        Array(candidates.flatMap { candidate in
            candidate.getRomsWithFiles().compactMap { rwf in
                var pathOptions = OptionsProps()
                pathOptions.commands = Array(options.getCommands())
                pathOptions.output = options.getOutput()
                pathOptions.outputConsoleTokens = options.getOutputConsoleTokens()
                return try? OutputFactory.getPath(
                    options: Options(pathOptions),
                    dat: dat,
                    game: candidate.getGame(),
                    rom: rwf.getRom(),
                    inputFile: rwf.getInputFile()
                ).dir
            }
        }.uniqued())
    }

    private func deleteMovedRoms(
        indexedRoms: IndexedFiles,
        movedWriteCandidates: [WriteCandidate],
        writtenFilesToExclude: [File]
    ) async throws {
        guard !movedWriteCandidates.isEmpty else { return }

        let progressBarName = "Deleting moved files"
        let progressBar = multiBar.addSingleBar(name: progressBarName)
        let deletedFilePaths = try await MovedROMDeleter(options: options, progressBar: progressBar).delete(
            indexedRoms: indexedRoms,
            movedWriteCandidates: movedWriteCandidates,
            writtenFilesToExclude: writtenFilesToExclude
        )

        progressBar.setName("Deleting empty input subdirectories")
        _ = try await InputSubdirectoriesDeleter(options: options, progressBar: progressBar).delete(
            movedRoms: movedWriteCandidates.flatMap { $0.getRomsWithFiles().map { $0.getInputFile() } }
        )

        progressBar.setName(progressBarName)
        progressBar.finishWithItems(count: deletedFilePaths.count, noun: "moved file", verb: "deleted")
        if deletedFilePaths.isEmpty {
            progressBar.delete()
        } else {
            progressBar.freeze()
        }
    }

    private func processOutputCleaner(
        dirsToClean: [String],
        writtenFilesToExclude: [File]
    ) async throws -> [String] {
        guard options.shouldWrite(), options.shouldClean(), !dirsToClean.isEmpty else { return [] }

        let progressBar = multiBar.addSingleBar(name: "Cleaning output directory")
        let uniqueDirs = Array(dirsToClean.uniqued())
        let filesCleaned = try await DirectoryCleaner(options: options, progressBar: progressBar)
            .clean(dirsToClean: uniqueDirs, filesToExclude: writtenFilesToExclude)
        progressBar.finishWithItems(count: filesCleaned.count, noun: "file", verb: "recycled")
        progressBar.freeze()
        return filesCleaned
    }

    private func processReportGenerator(
        scannedRomFiles: [File],
        cleanedOutputFiles: [String],
        datsStatuses: [DATStatus]
    ) async throws {
        guard options.shouldReport() else { return }

        let reportProgressBar = multiBar.addSingleBar(
            name: "Generating report",
            symbol: ProgressBarSymbol.writing
        )
        try await ReportGenerator(options: options, progressBar: reportProgressBar).generate(
            scannedRomFiles: scannedRomFiles,
            cleanedOutputFiles: cleanedOutputFiles,
            datStatuses: datsStatuses
        )
    }
}

public struct CandidateWriterResults: Sendable {
    public var wrote: [WriteCandidate]
    public var moved: [WriteCandidate]
}

private final class DatProcessResults: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var writerResults = CandidateWriterResults(wrote: [], moved: [])
    private(set) var filesToExclude: [File] = []
    private(set) var romOutputDirs: [String] = []
    private(set) var datsStatuses: [DATStatus] = []

    func merge(
        excludeFiles: [File],
        outputDirs: [String],
        writerResults: CandidateWriterResults,
        datStatus: DATStatus
    ) {
        lock.lock()
        defer { lock.unlock() }
        filesToExclude.append(contentsOf: excludeFiles)
        romOutputDirs.append(contentsOf: outputDirs)
        self.writerResults.moved.append(contentsOf: writerResults.moved)
        self.writerResults.wrote.append(contentsOf: writerResults.wrote)
        datsStatuses.append(datStatus)
    }
}

public enum AsyncUtil {
    public static func eachLimit<T: Sendable>(
        _ items: [T],
        limit: Int,
        _ body: @escaping @Sendable (T) async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            var iterator = items.makeIterator()
            var running = 0
            while running < limit, let item = iterator.next() {
                running += 1
                group.addTask { try await body(item) }
            }
            for try await _ in group {
                running -= 1
                if let item = iterator.next() {
                    running += 1
                    group.addTask { try await body(item) }
                }
            }
        }
    }
}
