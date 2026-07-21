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
            Logger.shared.trace("checking Windows for symlink permissions")
            if !(await FsUtil.canSymlink(Temp.getTempDir())) {
                throw IgirException(
                    "\(PackageInfo.name) does not have permissions to create symlinks, please try running as administrator"
                )
            }
            Logger.shared.trace("Windows has symlink permissions")
        }

        if options.shouldLink(), options.getLinkMode() == .hardlink {
            let outputDirRoot = options.getOutputDirRoot()
            if !(await FsUtil.canHardlink(dirPath: outputDirRoot)) {
                throw IgirException("the filesystem that '\(outputDirRoot)' is on does not support hard-linking")
            }
        }

        let fileCache = FileCache()
        if options.getDisableCache() {
            Logger.shared.trace("disabling the file cache")
            fileCache.disable()
        } else if let cachePath = try await getCachePath(),
                  ProcessInfo.processInfo.environment["NODE_ENV"] != "test" {
            if await FsUtil.exists(cachePath) {
                Logger.shared.trace("loading the existing file cache at '\(cachePath)'")
            } else {
                Logger.shared.trace("creating a new file cache at '\(cachePath)'")
            }
            try await fileCache.loadFile(cachePath)
        } else {
            Logger.shared.trace("not using a file for the file cache")
        }

        let fileFactory = FileFactory(fileCache: fileCache)
        let readerSemaphore = MappableSemaphore(threads: options.getReaderThreads())
        let writerSemaphore = CandidateWriterSemaphore(threads: options.getWriterThreads())
        let moveMutex = FileMoveMutex(maxLocks: options.getReaderThreads() * 100)

        var dats = try await processDatScanner(fileFactory: fileFactory, readerSemaphore: readerSemaphore)
        let indexedRoms = try await processRomScanner(
            dats: dats,
            fileFactory: fileFactory,
            readerSemaphore: readerSemaphore,
            checksumBitmask: determineScanningBitmask(dats: dats),
            shouldChecksumArchives: determineScanningChecksumArchives(dats: dats)
        )
        let roms = indexedRoms.getFiles()
        let patches = try await processPatchScanner(fileFactory: fileFactory, readerSemaphore: readerSemaphore)

        let datProcessProgressBar = await multiBar.addSingleBar(
            name: "Processing DATs",
            symbol: ProgressBarSymbol.none,
            total: dats.count,
            progressBarSizeMultiplier: 2
        )
        if dats.isEmpty {
            dats = try await DatGameInferrer(options: options, progressBar: datProcessProgressBar).infer(roms)
            await datProcessProgressBar.setTotal(dats.count)
        }
        if dats.count <= 1 {
            await datProcessProgressBar.delete()
        }

        var candidateWriterResults = CandidateWriterResults(wrote: [], moved: [])
        var filesToExcludeFromCleaning: [File] = []
        var romOutputDirs: [String] = []
        var datsStatuses: [DATStatus] = []

        Logger.shared.trace("processing \(IntlUtil.toLocaleString(dats.count)) DAT\(dats.count == 1 ? "" : "s")")

        try await AsyncUtil.eachLimit(dats, limit: options.getDatThreads()) { dat in
            await datProcessProgressBar.incrementInProgress()

            let progressBar = await self.multiBar.addSingleBar(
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

            for candidate in candidates {
                for rwf in candidate.getRomsWithFiles() where !rwf.getInputFile().getCanBeCandidateInput() {
                    filesToExcludeFromCleaning.append(rwf.getOutputFile())
                }
            }
            romOutputDirs.append(contentsOf: self.getCandidateOutputDirs(dat: processedDat, candidates: candidates))

            let writerResults = try await CandidateWriter(
                options: self.options,
                progressBar: progressBar,
                fileFactory: fileFactory,
                writerSemaphore: writerSemaphore,
                moveMutex: moveMutex
            ).write(dat: processedDat, candidates: candidates)
            candidateWriterResults.moved.append(contentsOf: writerResults.moved)
            candidateWriterResults.wrote.append(contentsOf: writerResults.wrote)

            let playlistPaths = try await PlaylistCreator(options: self.options, progressBar: progressBar)
                .write(dat: processedDat, candidates: candidates)
            for filePath in playlistPaths {
                filesToExcludeFromCleaning.append(try await File.fileOf(filePath: filePath))
            }

            let dir2DatPath = try await Dir2DatCreator(options: self.options, progressBar: progressBar)
                .create(dat: processedDat, candidates: candidates)
            if let dir2DatPath {
                filesToExcludeFromCleaning.append(try await File.fileOf(filePath: dir2DatPath))
            }

            let fixdatPath = try await FixdatCreator(options: self.options, progressBar: progressBar)
                .create(originalDat: processedDat, candidates: candidates)
            if let fixdatPath {
                filesToExcludeFromCleaning.append(try await File.fileOf(filePath: fixdatPath))
            }

            let datStatus = StatusGenerator(options: self.options, progressBar: progressBar)
                .generate(processedDat, candidates: candidates)
            datsStatuses.append(datStatus)

            var finishLines = [datStatus.toConsole(self.options)]
            if let dir2DatPath { finishLines.append("dir2dat: \(dir2DatPath)") }
            if let fixdatPath { finishLines.append("Fixdat: \(fixdatPath)") }
            let finishText = finishLines.filter { !$0.isEmpty }.joined(separator: "\n")

            await progressBar.finish(finishText)

            if !candidates.isEmpty || self.options.shouldDir2Dat() || self.options.shouldFixdat() {
                await progressBar.freeze()
            } else {
                await progressBar.delete()
            }

            Logger.shared.trace("done processing DAT")
            await datProcessProgressBar.incrementCompleted()
        }

        Logger.shared.trace("done processing \(IntlUtil.toLocaleString(dats.count)) DAT\(dats.count == 1 ? "" : "s")")
        await datProcessProgressBar.finishWithItems(dats.count, itemName: "DAT", verb: "processed")
        await datProcessProgressBar.delete()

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

        Timer.cancelAll()
    }

    private func getCachePath() async throws -> String? {
        let defaultFileName = "\(PackageInfo.name).cache"

        var cachePath = options.getCachePath()
        if let cachePath, await FsUtil.isDirectory(cachePath) {
            cachePath = (cachePath as NSString).appendingPathComponent(defaultFileName)
            Logger.shared.warn("A directory was provided for the cache path instead of a file, using '\(cachePath)' instead")
        }
        if let cachePath, await FsUtil.isWritable(cachePath) {
            return cachePath
        }
        if options.getCachePath() != nil {
            Logger.shared.warn("Provided cache path isn't writable, using the default path")
        }

        let tmp = NSTemporaryDirectory()
        let candidates = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(defaultFileName).path,
            FileManager.default.currentDirectoryPath + "/" + defaultFileName,
        ].filter { !$0.isEmpty && !$0.hasPrefix(tmp) }
        let uniqueCandidates = ArrayUtil.unique(candidates)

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
            Logger.shared.warn("No DAT files provided, consider using some for the best results!")
            return []
        }

        let progressBar = await multiBar.addSingleBar(name: "Scanning for DATs")
        var dats = try await DatScanner(
            options: options,
            progressBar: progressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readableSemaphore
        ).scan()
        if dats.isEmpty { throw IgirException("No valid DAT files found!") }

        if dats.count == 1 {
            if options.getDirDatName() {
                Logger.shared.warn("--dir-dat-name is most helpful when processing multiple DATs, only one DAT was found")
            }
            if options.getDirDatDescription() {
                Logger.shared.warn("--dir-dat-description is most helpful when processing multiple DATs, only one DAT was found")
            }
        }

        if options.getDatCombine() {
            await progressBar.resetProgress(1)
            dats = [DatCombiner(progressBar: progressBar).combine(dats)]
        }

        await progressBar.finishWithItems(
            dats.count,
            itemName: "DAT",
            verb: options.getDatCombine() ? "combined" : "found"
        )
        await progressBar.freeze()
        return dats
    }

    private func determineScanningBitmask(dats: [DAT]) -> Int {
        let minimumChecksum = options.getInputChecksumMin()?.rawValue ?? ChecksumBitmask.none.rawValue
        let maximumChecksum = options.getInputChecksumMax()?.rawValue ?? ChecksumBitmask.sha1.rawValue
        var matchChecksum = minimumChecksum

        if options.getPatchFileCount() > 0, matchChecksum & ChecksumBitmask.crc32.rawValue == 0 {
            matchChecksum |= ChecksumBitmask.crc32.rawValue
            Logger.shared.trace("using patch files, enabling CRC32 file checksums")
        }

        if options.shouldDir2Dat() {
            for bitmask in ChecksumBitmask.allCases.map(\.rawValue) where bitmask >= minimumChecksum && bitmask <= maximumChecksum {
                if matchChecksum & bitmask == 0 {
                    matchChecksum |= bitmask
                    Logger.shared.trace("generating a dir2dat, enabling \(ChecksumBitmask(rawValue: bitmask)?.name ?? "") file checksums")
                }
            }
        }

        if dats.isEmpty {
            for bitmask in ChecksumBitmask.allCases.map(\.rawValue) where bitmask >= minimumChecksum && bitmask <= maximumChecksum {
                if matchChecksum & bitmask == 0 {
                    matchChecksum |= bitmask
                    Logger.shared.trace("no DATs provided, enabling \(ChecksumBitmask(rawValue: bitmask)?.name ?? "") file checksums")
                }
            }
        }

        for dat in dats {
            let datMinimumRomBitmask = dat.getRequiredRomChecksumBitmask()
            for bitmask in ChecksumBitmask.allCases.map(\.rawValue)
            where bitmask >= minimumChecksum && bitmask <= maximumChecksum
                && matchChecksum & bitmask == 0
                && datMinimumRomBitmask & bitmask != 0 {
                matchChecksum |= bitmask
                Logger.shared.trace("\(dat.getName()): needs \(ChecksumBitmask(rawValue: bitmask)?.name ?? "") file checksums for ROMs, enabling")
            }

            if options.getExcludeDisks() { continue }
            let datMinimumDiskBitmask = dat.getRequiredDiskChecksumBitmask()
            for bitmask in ChecksumBitmask.allCases.map(\.rawValue)
            where bitmask >= minimumChecksum && bitmask <= maximumChecksum
                && matchChecksum & bitmask == 0
                && datMinimumDiskBitmask & bitmask != 0 {
                matchChecksum |= bitmask
                Logger.shared.trace("\(dat.getName()): needs \(ChecksumBitmask(rawValue: bitmask)?.name ?? "") file checksums for disks, enabling")
            }
        }

        if matchChecksum == ChecksumBitmask.none.rawValue {
            matchChecksum |= ChecksumBitmask.crc32.rawValue
            Logger.shared.trace("at least one checksum algorithm is required, enabling CRC32 file checksums")
        }
        return matchChecksum
    }

    private func determineScanningChecksumArchives(dats: [DAT]) -> Bool {
        switch options.getInputChecksumArchives() {
        case .never: return false
        case .always: return true
        case .auto:
            return dats.contains { dat in
                dat.isMame() && dat.getGames().contains { game in
                    game.getRoms().contains { rom in
                        let isArchive = FileFactory.isExtensionArchive(rom.getName())
                        if isArchive {
                            Logger.shared.trace("\(dat.getName()): contains archives, enabling checksum calculation of raw archive contents")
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
        let romProgressBar = await multiBar.addSingleBar(name: "Scanning for ROMs")
        let rawRomFiles = try await RomScanner(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).scan(checksumBitmask: checksumBitmask, shouldChecksumArchives: shouldChecksumArchives)

        if dats.contains(where: { !$0.isMame() }) {
            let chds = rawRomFiles.compactMap { ($0 as? ArchiveEntry)?.getArchive() }.compactMap { $0 as? Chd }
            for chd in chds {
                let info = try await chd.getInfo()
                if info.type == .cdRom {
                    Logger.shared.warn("\(chd.getFilePath()): quick checksumming will not process .cue/.bin files in CD-ROM CHDs!")
                    break
                }
            }
        }

        let romScannerProgressBarName = await romProgressBar.getName()
        await romProgressBar.setName("Detecting ROM headers")
        let romFilesWithHeaders = try await RomHeaderProcessor(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).process(rawRomFiles)

        await romProgressBar.setName("Detecting ROM trimming")
        let romFilesWithTrimming = try await RomTrimProcessor(
            options: options,
            progressBar: romProgressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).process(romFilesWithHeaders)

        await romProgressBar.setName("Indexing ROMs")
        let indexedRomFiles = RomIndexer(options: options, progressBar: romProgressBar).index(romFilesWithTrimming)

        await romProgressBar.setName(romScannerProgressBarName ?? "")
        await romProgressBar.finishWithItems(romFilesWithTrimming.count, itemName: "file", verb: "found")
        await romProgressBar.freeze()
        return indexedRomFiles
    }

    private func processPatchScanner(
        fileFactory: FileFactory,
        readerSemaphore: MappableSemaphore
    ) async throws -> [Patch] {
        guard options.getPatchFileCount() > 0 else { return [] }

        let progressBar = await multiBar.addSingleBar(name: "Scanning for patches")
        let patches = try await PatchScanner(
            options: options,
            progressBar: progressBar,
            fileFactory: fileFactory,
            mappableSemaphore: readerSemaphore
        ).scan()
        await progressBar.finishWithItems(patches.count, itemName: "patch", verb: "found")
        await progressBar.freeze()
        return patches
    }

    private func processDat(progressBar: ProgressBar, dat: DAT) -> DAT {
        [
            { DatParentInferrer(options: options, progressBar: progressBar).infer($0) },
            { DatMergerSplitter(options: options, progressBar: progressBar).merge($0) },
            { DatDiscMerger(options: options, progressBar: progressBar).merge($0) },
            { DatFilter(options: options, progressBar: progressBar).filter($0) },
            { DatPreferer(options: options, progressBar: progressBar).prefer($0) },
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
            options: options, progressBar: progressBar, fileFactory: fileFactory, readerSemaphore: readerSemaphore
        ).hash(dat: dat, candidates: candidates)

        candidates = CandidatePostProcessor(options: options, progressBar: progressBar)
            .process(dat: dat, candidates: candidates)

        let invalid = CandidateValidator(options: options, progressBar: progressBar)
            .validate(dat: dat, candidates: candidates)
        if !invalid.isEmpty { return [] }

        CandidateMergeSplitValidator(options: options, progressBar: progressBar)
            .validate(dat: dat, candidates: candidates)

        return CandidateCombiner(options: options, progressBar: progressBar)
            .combine(dat: dat, candidates: candidates)
    }

    private func getCandidateOutputDirs(dat: DAT, candidates: [WriteCandidate]) -> [String] {
        ArrayUtil.unique(candidates.flatMap { candidate in
            candidate.getRomsWithFiles().compactMap { rwf in
                OutputFactory.getPath(
                    options: Options(
                        commands: options.getCommands(),
                        output: options.getOutput(),
                        outputConsoleTokens: options.getOutputConsoleTokens()
                    ),
                    dat: dat,
                    game: candidate.getGame(),
                    rom: rwf.getRom(),
                    inputFile: rwf.getInputFile()
                ).dir
            }
        })
    }

    private func deleteMovedRoms(
        indexedRoms: IndexedFiles,
        movedWriteCandidates: [WriteCandidate],
        writtenFilesToExclude: [File]
    ) async throws {
        guard !movedWriteCandidates.isEmpty else { return }

        let progressBarName = "Deleting moved files"
        let progressBar = await multiBar.addSingleBar(name: progressBarName)
        let deletedFilePaths = try await MovedRomDeleter(options: options, progressBar: progressBar).delete(
            indexedRoms: indexedRoms,
            movedWriteCandidates: movedWriteCandidates,
            writtenFilesToExclude: writtenFilesToExclude
        )

        await progressBar.setName("Deleting empty input subdirectories")
        try await InputSubdirectoriesDeleter(options: options, progressBar: progressBar).delete(
            movedRoms: movedWriteCandidates.flatMap { $0.getRomsWithFiles().map { $0.getInputFile() } }
        )

        await progressBar.setName(progressBarName)
        await progressBar.finishWithItems(deletedFilePaths.count, itemName: "moved file", verb: "deleted")
        if deletedFilePaths.isEmpty {
            await progressBar.delete()
        } else {
            await progressBar.freeze()
        }
    }

    private func processOutputCleaner(
        dirsToClean: [String],
        writtenFilesToExclude: [File]
    ) async throws -> [String] {
        guard options.shouldWrite(), options.shouldClean(), !dirsToClean.isEmpty else { return [] }

        let progressBar = await multiBar.addSingleBar(name: "Cleaning output directory")
        let uniqueDirs = ArrayUtil.unique(dirsToClean)
        let filesCleaned = try await DirectoryCleaner(options: options, progressBar: progressBar)
            .clean(dirsToClean: uniqueDirs, filesToExclude: writtenFilesToExclude)
        await progressBar.finishWithItems(filesCleaned.count, itemName: "file", verb: "recycled")
        await progressBar.freeze()
        return filesCleaned
    }

    private func processReportGenerator(
        scannedRomFiles: [File],
        cleanedOutputFiles: [String],
        datsStatuses: [DATStatus]
    ) async throws {
        guard options.shouldReport() else { return }

        let reportProgressBar = await multiBar.addSingleBar(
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
