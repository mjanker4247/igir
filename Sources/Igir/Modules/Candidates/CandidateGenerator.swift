import Foundation
import IgirTorrentZip

/// For every game in a DAT, look for its ROMs in the scanned ROM list and return candidates.
public final class CandidateGenerator: Module {
    private let options: Options
    private let fileFactory: FileFactory
    private let readerSemaphore: MappableSemaphore

    public init(
        options: Options,
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        readerSemaphore: MappableSemaphore
    ) {
        self.options = options
        self.fileFactory = fileFactory
        self.readerSemaphore = readerSemaphore
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateGenerator.self))
    }

    public func generate(dat: any DAT, indexedFiles: IndexedFiles) async throws -> [WriteCandidate] {
        guard !indexedFiles.getFiles().isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no input ROMs to make candidates from")
            return []
        }

        prefixedLogger.trace("\(dat.getName()): generating candidates")
        progressBar.setSymbol(ProgressBarSymbol.candidateGenerating)
        progressBar.resetProgress(dat.getGames().count)

        let candidates = try await readerSemaphore.map(dat.getGames()) { game in
            self.progressBar.incrementInProgress(1)
            let childBar = self.progressBar.addChildBar(options: SingleBarOptions(name: game.getName()))
            defer { childBar.delete() }

            var gameCandidates: [WriteCandidate] = []
            do {
                gameCandidates = try await self.buildCandidatesForGame(dat: dat, game: game, indexedFiles: indexedFiles)
                if let first = gameCandidates.first {
                    let inputs = first.getRomsWithFiles().map { $0.getInputFile().toString() }.uniqued()
                    self.prefixedLogger.trace("\(dat.getName()): \(game.getName()): found candidate: \(inputs.joined(separator: ", "))")
                }
            } catch let error as TokenReplacementException {
                self.prefixedLogger.debug("\(dat.getName()): \(game.getName()): failed to generate candidate: \(error.message)")
            }
            self.progressBar.incrementCompleted(1)
            return gameCandidates
        }.flatMap { $0 }

        let size = candidates.flatMap { $0.getRomsWithFiles() }.reduce(Int64(0)) { $0 + Int64($1.getRom().getSize()) }
        prefixedLogger.trace("\(dat.getName()): generated \(FsUtil.sizeReadable(size)) of \(IntlUtil.toLocaleString(candidates.count)) candidate\(candidates.count == 1 ? "" : "s")")
        prefixedLogger.trace("\(dat.getName()): done generating candidates")
        return candidates
    }

    private func buildCandidatesForGame(dat: any DAT, game: Game, indexedFiles: IndexedFiles) async throws -> [WriteCandidate] {
        let gameRoms = game.getRoms() + (options.getExcludeDisks() ? [] : game.getDisks())

        let romsAndInputFiles: [(ROM, [File])] = gameRoms.map { rom in
            if !options.shouldLink(), rom.getSize() == 0,
               ["00000000", "d41d8cd98f00b204e9800998ecf8427e", "da39a3ee5e6b4b0d3255bfef95601890afd80709",
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"].contains(rom.getCrc32() ?? rom.getMd5() ?? rom.getSha1() ?? rom.getSha256() ?? "") {
                let found = indexedFiles.findFiles(rom: rom)
                return (rom, found.isEmpty ? [ZeroSizeFile.getInstance()] : found)
            }
            return (rom, indexedFiles.findFiles(rom: rom))
        }

        if !romsAndInputFiles.isEmpty,
           romsAndInputFiles.reduce(0, { $0 + $1.1.count }) == 0 {
            return []
        }

        let romsAndLegalInputFiles = filterLegalInputFilesForGame(dat: dat, game: game, romsToInputFiles: romsAndInputFiles)
        let romsToOptimalInputFile = findOptimalInputFileForGame(
            dat: dat, game: game, gameRoms: gameRoms,
            romsAndInputFiles: romsAndLegalInputFiles, indexedFiles: indexedFiles
        )

        let romsAndRomsWithFiles: [(ROM, ROMWithFiles?)] = try await withThrowingTaskGroup(of: (ROM, ROMWithFiles?).self) { group in
            for (rom, _) in romsAndLegalInputFiles {
                group.addTask {
                    try await self.buildRomRomWithFilesPair(dat: dat, game: game, rom: rom, romsToInputFiles: romsToOptimalInputFile)
                }
            }
            var results: [(ROM, ROMWithFiles?)] = []
            for try await pair in group { results.append(pair) }
            return results
        }

        let foundRomsWithFiles = romsAndRomsWithFiles.compactMap(\.1)
        if !romsAndRomsWithFiles.isEmpty && foundRomsWithFiles.isEmpty {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): could not find any valid input file for any ROM, game cannot be written")
            return []
        }

        let foundRomsWithArchiveFiles = try await buildRomsWithArchiveEntries(dat: dat, game: game, foundRomsWithFiles: foundRomsWithFiles)
        if foundRomsWithArchiveFiles.count < foundRomsWithFiles.count { return [] }

        let missingRoms = romsAndRomsWithFiles.filter { $0.1 == nil }.map(\.0)
        if !missingRoms.isEmpty && !options.getAllowIncompleteSets() {
            if !foundRomsWithArchiveFiles.isEmpty {
                logMissingRomFiles(dat: dat, game: game, foundRomsWithFiles: foundRomsWithArchiveFiles, missingRoms: missingRoms)
            }
            return []
        }

        if hasConflictingOutputFiles(dat: dat, romsWithFiles: foundRomsWithArchiveFiles) { return [] }

        if !options.shouldZip() && !options.shouldExtract() && !options.getAllowExcessSets() &&
            hasExcessFiles(dat: dat, game: game, romsWithFiles: foundRomsWithArchiveFiles, indexedFiles: indexedFiles) {
            return []
        }

        return try await generateWriteCandidates(dat: dat, game: game, foundRomsWithFiles: foundRomsWithArchiveFiles)
    }

    private func filterLegalInputFilesForGame(dat: any DAT, game: Game, romsToInputFiles: [(ROM, [File])]) -> [(ROM, [File])] {
        romsToInputFiles.map { rom, inputFiles in
            guard !inputFiles.isEmpty else { return (rom, inputFiles) }

            let isRawWriting = options.shouldWrite() && !options.shouldExtractRom(rom) && !options.shouldZipRom(rom)
            let filtered = inputFiles.filter { inputFile in
                if !isRawWriting, let entry = inputFile as? any ArchiveEntryProtocol, !(rom is Disk), !entry.canExtract() {
                    prefixedLogger.trace("\(dat.getName()): \(game.getName()): \(rom.getName()): can't use archive because it can't be extracted: \(entry)")
                    return false
                }
                if isRawWriting, let entry = inputFile as? any ArchiveEntryProtocol, !rom.getName().trimmingCharacters(in: .whitespaces).isEmpty,
                   entry.getArchive().hasMeaningfulEntryPaths() {
                    if let outputPath = try? OutputFactory.getPath(options: options, dat: dat, game: game, rom: rom, inputFile: inputFile),
                       outputPath.entryPath != entry.getExtractedFilePath() {
                        prefixedLogger.trace("\(dat.getName()): \(game.getName()): \(rom.getName()): can't use archive because the entry '\(entry.getExtractedFilePath())' doesn't have the correct path '\(outputPath.entryPath)'")
                        return false
                    }
                }
                return true
            }
            return (rom, filtered)
        }
    }

    private func findOptimalInputFileForGame(
        dat: any DAT, game: Game, gameRoms: [ROM], romsAndInputFiles: [(ROM, [File])], indexedFiles: IndexedFiles
    ) -> [String: File] {
        guard !romsAndInputFiles.isEmpty else { return [:] }
        if let merged = game as? MergedDiscGame {
            return findOptimalInputFilesForMergedDiscGame(dat: dat, game: merged, romsAndInputFiles: romsAndInputFiles, indexedFiles: indexedFiles)
        }
        if let archiveWithEveryRom = findArchiveFileWithEveryRomForGame(dat: dat, game: game, gameRoms: gameRoms, romsAndInputFiles: romsAndInputFiles, indexedFiles: indexedFiles) {
            return archiveWithEveryRom
        }
        var result: [String: File] = [:]
        for (rom, inputFiles) in romsAndInputFiles where !inputFiles.isEmpty {
            result[rom.hashCode()] = inputFiles[0]
        }
        return result
    }

    private func findOptimalInputFilesForMergedDiscGame(
        dat: any DAT, game: MergedDiscGame, romsAndInputFiles: [(ROM, [File])], indexedFiles: IndexedFiles
    ) -> [String: File] {
        func entryKey(_ rom: ROM) -> String { "\(rom.getName())|\(rom.hashCode())" }
        let entriesByKey = Dictionary(uniqueKeysWithValues: romsAndInputFiles.map { (entryKey($0.0), $0) })
        var filesByKey: [String: File] = [:]

        for subGame in game.getSubGames() {
            let subGameRoms = subGame.getRoms()
            let subGameRomsAndInputFiles = subGameRoms.compactMap { entriesByKey[entryKey($0)] }
            guard !subGameRomsAndInputFiles.isEmpty else { continue }
            guard let archiveWithEveryRom = findArchiveFileWithEveryRomForGame(
                dat: dat, game: subGame, gameRoms: subGameRoms,
                romsAndInputFiles: subGameRomsAndInputFiles, indexedFiles: indexedFiles
            ) else { continue }
            for (romHash, inputFile) in archiveWithEveryRom {
                if let rom = subGameRoms.first(where: { $0.hashCode() == romHash }) {
                    filesByKey[entryKey(rom)] = inputFile
                }
            }
        }

        var resolved: [String: File] = [:]
        for (rom, inputFiles) in romsAndInputFiles {
            if let inputFile = filesByKey[entryKey(rom)] ?? inputFiles.first {
                resolved[rom.hashCode()] = inputFile
            }
        }
        return resolved
    }

    private func findArchiveFileWithEveryRomForGame(
        dat: any DAT, game: Game, gameRoms: [ROM], romsAndInputFiles: [(ROM, [File])], indexedFiles: IndexedFiles
    ) -> [String: File]? {
        guard !gameRoms.isEmpty else { return nil }
        if gameRoms.allSatisfy({ options.shouldExtractRom($0) }) { return nil }

        var inputArchivesToRoms: [ObjectIdentifier: (any Archive, Set<String>)] = [:]
        for (rom, files) in romsAndInputFiles {
            for file in files {
                guard let entry = file as? any ArchiveEntryProtocol else { continue }
                guard let archive = entry.getArchive() as? Archive else { continue }
                let id = ObjectIdentifier(archive)
                var pair = inputArchivesToRoms[id] ?? (archive, [])
                pair.1.insert(rom.hashCode())
                inputArchivesToRoms[id] = pair
            }
        }

        let gameHashCodes = gameRoms.map { $0.hashCode() }.joined(separator: ",")
        let archivesWithEveryRom = inputArchivesToRoms.values.compactMap { archive, roms -> (any Archive)? in
            let romHashCodes = roms.sorted().joined(separator: ",")
            if romHashCodes == gameHashCodes { return archive }
            if archive is ChdBinCue,
               gameRoms.allSatisfy({ !options.shouldZipRom($0) && !options.shouldExtractRom($0) }),
               Self.onlyCueFilesMissingFromChd(game: game, foundRoms: gameRoms.filter { roms.contains($0.hashCode()) }) {
                return archive
            }
            return nil
        }

        let filesByPath = indexedFiles.getFilesByFilePath()
        let filteredArchivesWithEveryRom = archivesWithEveryRom.filter { archive in
            let unusedEntries = findArchiveUnusedEntryPaths(archive: archive, inputFiles: romsAndInputFiles.flatMap(\.1), indexedFiles: indexedFiles)
            if !unusedEntries.isEmpty {
                prefixedLogger.trace("\(dat.getName()): \(game.getName()): not preferring archive that contains every ROM, plus the excess entries:\n\(unusedEntries.map { "  \($0)" }.joined(separator: "\n"))")
                return false
            }
            return !options.shouldZip() || archive is Zip
        }.sorted { a, b in
            let aIsOutput = filesByPath[a.getFilePath()]?.contains(where: { $0.getCanBeCandidateInput() }) == true ? 0 : 1
            let bIsOutput = filesByPath[b.getFilePath()]?.contains(where: { $0.getCanBeCandidateInput() }) == true ? 0 : 1
            if aIsOutput != bIsOutput { return aIsOutput < bIsOutput }
            let aEntries = filesByPath[a.getFilePath()]?.count ?? 0
            let bEntries = filesByPath[b.getFilePath()]?.count ?? 0
            if aEntries != bEntries { return aEntries < bEntries }
            let aChd = a is Chd ? 1 : 0
            let bChd = b is Chd ? 1 : 0
            if aChd != bChd { return bChd < aChd }
            let aGameName = (a.getFilePath() as NSString).lastPathComponent.contains(game.getName()) ? 1 : 0
            let bGameName = (b.getFilePath() as NSString).lastPathComponent.contains(game.getName()) ? 1 : 0
            return bGameName < aGameName
        }

        guard let archiveWithEveryRom = filteredArchivesWithEveryRom.first else { return nil }
        if filteredArchivesWithEveryRom.count > 1 {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): preferring input archive that contains every ROM: '\(archiveWithEveryRom.getFilePath())'; ignoring:\n\(filteredArchivesWithEveryRom.dropFirst().map { "  \($0.getFilePath())" }.joined(separator: "\n"))")
        } else {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): preferring input archive that contains every ROM: '\(archiveWithEveryRom.getFilePath())'")
        }

        var result: [String: File] = [:]
        for (rom, inputFiles) in romsAndInputFiles {
            let archiveEntries = inputFiles.compactMap { inputFile -> (any ArchiveEntryProtocol)? in
                guard let entry = inputFile as? any ArchiveEntryProtocol,
                      entry.getFilePath() == archiveWithEveryRom.getFilePath(),
                      entry.getArchive() === archiveWithEveryRom else { return nil }
                return entry
            }
            var archiveEntry = archiveEntries.first(where: { $0.getEntryPath() == rom.getName() }) ?? archiveEntries.first
            if archiveEntry == nil, rom.getName().lowercased().hasSuffix(".cue"), archiveWithEveryRom is ChdBinCue {
                archiveEntry = filesByPath[archiveWithEveryRom.getFilePath()]?
                    .compactMap { $0 as? any ArchiveEntryProtocol }
                    .first { $0.getExtractedFilePath().lowercased().hasSuffix(".cue") }
            }
            if let archiveEntry { result[rom.hashCode()] = archiveEntry as! File }
        }
        return result.isEmpty ? nil : result
    }

    private func buildRomRomWithFilesPair(
        dat: any DAT, game: Game, rom: ROM, romsToInputFiles: [String: File]
    ) async throws -> (ROM, ROMWithFiles?) {
        guard var inputFile = romsToInputFiles[rom.hashCode()] else { return (rom, nil) }

        if !options.shouldWrite() && !options.shouldTest() {
            return (rom, ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: inputFile))
        }

        if inputFile.getFileHeader() != nil && !options.shouldWrite() {
            inputFile = inputFile.withoutFileHeader()
        }
        if !inputFile.getPaddings().isEmpty && !options.shouldWrite() {
            inputFile = inputFile.withPaddings([])
        }

        func checksumMatches(_ file: File) -> Bool {
            (file.getCrc32() != nil && file.getCrc32() == rom.getCrc32()) ||
            (file.getMd5() != nil && file.getMd5() == rom.getMd5()) ||
            (file.getSha1() != nil && file.getSha1() == rom.getSha1()) ||
            (file.getSha256() != nil && file.getSha256() == rom.getSha256())
        }

        if inputFile.getFileHeader() != nil && checksumMatches(inputFile) &&
            !options.canRemoveHeader((inputFile.getExtractedFilePath() as NSString).pathExtension) {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): not removing header, ignoring that one was found for: \(inputFile)")
            inputFile = inputFile.withoutFileHeader()
        }
        if !inputFile.getPaddings().isEmpty && checksumMatches(inputFile) {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): not adding padding, ignoring that file is trimmed: \(inputFile)")
            inputFile = inputFile.withPaddings([])
        }
        if inputFile.getFileHeader() != nil && !checksumMatches(inputFile) && options.shouldLink() {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): can't use headered ROM as target for link: \(inputFile)")
            return (rom, nil)
        }
        if !inputFile.getPaddings().isEmpty {
            let desiredPadding = inputFile.getPaddings().first { padding in
                (padding.getCrc32() != nil && padding.getCrc32() == rom.getCrc32()) ||
                (padding.getMd5() != nil && padding.getMd5() == rom.getMd5()) ||
                (padding.getSha1() != nil && padding.getSha1() == rom.getSha1()) ||
                (padding.getSha256() != nil && padding.getSha256() == rom.getSha256())
            }
            inputFile = desiredPadding == nil ? inputFile.withPaddings([]) :
                inputFile.withPaddings(options.getTrimAddPadding() ? [desiredPadding!] : [])
        }

        do {
            guard let outputFile = try await getOutputFile(dat: dat, game: game, rom: rom, inputFile: inputFile) else {
                return (rom, nil)
            }
            return (rom, ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: outputFile))
        } catch {
            prefixedLogger.error("\(dat.getName()): \(game.getName()): \(error)")
            return (rom, nil)
        }
    }

    private func shouldGenerateArchiveFile(dat: any DAT, game: Game, romsWithFiles: [ROMWithFiles]) async throws -> String? {
        if options.shouldDir2Dat() { return "generating a dir2dat" }
        if options.getZipDatName() { return "zipping all ROMs from a DAT together later" }

        for romWithFiles in romsWithFiles {
            let rom = romWithFiles.getRom()
            let inputFile = romWithFiles.getInputFile()
            guard let entry = inputFile as? any ArchiveEntryProtocol else { return "input file isn't from an archive" }

            if inputFile.getFileHeader() != nil &&
                ((inputFile.getCrc32WithoutHeader() != nil && inputFile.getCrc32WithoutHeader() != rom.getCrc32()) ||
                 (inputFile.getMd5WithoutHeader() != nil && inputFile.getMd5WithoutHeader() != rom.getMd5()) ||
                 (inputFile.getSha1WithoutHeader() != nil && inputFile.getSha1WithoutHeader() != rom.getSha1()) ||
                 (inputFile.getSha256WithoutHeader() != nil && inputFile.getSha256WithoutHeader() != rom.getSha256())) {
                return "need to strip an existing ROM header during writing"
            }
            if !inputFile.getPaddings().isEmpty && inputFile.getPaddings().contains(where: { padding in
                (padding.getCrc32() != nil && padding.getCrc32() == rom.getCrc32()) ||
                (padding.getMd5() != nil && padding.getMd5() == rom.getMd5()) ||
                (padding.getSha1() != nil && padding.getSha1() == rom.getSha1()) ||
                (padding.getSha256() != nil && padding.getSha256() == rom.getSha256())
            }) {
                return "input file is trimmed and a padded file is expected"
            }
            if options.shouldExtractRom(rom) { return "input archive is being extracted" }
            if options.shouldZipRom(rom) && !(entry.getArchive() is Zip) {
                return "input archive is being zipped and it isn't already a zip"
            }
            if !rom.getName().trimmingCharacters(in: .whitespaces).isEmpty, entry.getArchive().hasMeaningfulEntryPaths(),
               let outputPath = try? OutputFactory.getPath(options: options, dat: dat, game: game, rom: rom, inputFile: inputFile),
               outputPath.entryPath != entry.getExtractedFilePath() {
                return "input entry path '\(entry.getExtractedFilePath())' doesn't have the correct path '\(outputPath.entryPath)'"
            }
        }

        if romsWithFiles.count > 1,
           Set(romsWithFiles.map { $0.getOutputFile().getFilePath() }).count > 1,
           game is MergedDiscGame {
            return nil
        }

        let uniqueInputPaths = Set(romsWithFiles.map { $0.getInputFile().getFilePath() })
        guard uniqueInputPaths.count == 1 else { return "input files are coming from different archives" }
        guard let inputEntry = romsWithFiles[0].getInputFile() as? any ArchiveEntryProtocol else { return nil }
        let inputArchive = inputEntry.getArchive()

        if let zipArchive = inputArchive as? Zip,
           romsWithFiles.allSatisfy({ options.shouldZipRom($0.getRom()) }) {
            let tzValidationResult = try await fileFactory.tzValidationFrom(zipArchive)
            if tzValidationResult == .invalid { return "input zip isn't a valid TorrentZip or RVZSTD archive" }
            if options.getZipFormat() == .torrentZip && tzValidationResult != .validTorrentZip {
                return "input zip isn't a valid TorrentZip archive (it's RVZSTD)"
            }
            if options.getZipFormat() == .rvzstd && tzValidationResult != .validRvZstd {
                return "input zip isn't a valid RVZSTD archive (it's TorrentZip)"
            }
        }
        return nil
    }

    private func buildRomsWithArchiveEntries(dat: any DAT, game: Game, foundRomsWithFiles: [ROMWithFiles]) async throws -> [ROMWithFiles] {
        guard !foundRomsWithFiles.isEmpty else { return foundRomsWithFiles }
        let preventionReason = try await shouldGenerateArchiveFile(dat: dat, game: game, romsWithFiles: foundRomsWithFiles)

        var results: [ROMWithFiles] = []
        for romWithFiles in foundRomsWithFiles {
            if preventionReason != nil && !(romWithFiles.getRom() is Disk) {
                if let entry = romWithFiles.getInputFile() as? any ArchiveEntryProtocol,
                   options.shouldWrite(), !options.shouldExtractRom(romWithFiles.getRom()), !options.shouldZipRom(romWithFiles.getRom()) {
                    prefixedLogger.trace("\(dat.getName()): \(game.getName()): \(romWithFiles.getRom().getName()): can't raw-write archive: \(preventionReason!)")
                    continue
                }
                results.append(romWithFiles)
                continue
            }
            guard let entry = romWithFiles.getInputFile() as? any ArchiveEntryProtocol,
                  let oldInputFile = entry as? File else {
                results.append(romWithFiles)
                continue
            }
            do {
                let size = Int(try await FsUtil.size(oldInputFile.getFilePath()))
                let newInputFile = ArchiveFile(entry, fileProps: FileProps(
                    filePath: oldInputFile.getFilePath(),
                    size: size,
                    checksumBitmask: oldInputFile.getChecksumBitmask()
                ))
                results.append(romWithFiles.withInputFile(newInputFile))
            } catch {
                prefixedLogger.warn("\(dat.getName()): \(game.getName()): \(error)")
            }
        }
        return results
    }

    private func logMissingRomFiles(
        dat: any DAT, game: Game, foundRomsWithFiles: [ROMWithFiles], missingRoms: [ROM]
    ) {
        if foundRomsWithFiles.allSatisfy({ $0.getInputFile() is ZeroSizeFile }) {
            return
        }

        var message = "\(dat.getName()): \(game.getName()): found \(IntlUtil.toLocaleString(foundRomsWithFiles.count)) file\(foundRomsWithFiles.count == 1 ? "" : "s"), missing \(IntlUtil.toLocaleString(missingRoms.count)) file\(missingRoms.count == 1 ? "" : "s"):"
        for rom in missingRoms {
            message += "\n  \(rom.getName())"
        }
        prefixedLogger.trace(message)

        if missingRoms.allSatisfy({ $0.getName().lowercased().hasSuffix(".cue") }) {
            let chdInputFile = foundRomsWithFiles
                .map { $0.getInputFile() }
                .first { inputFile in
                    guard let entry = inputFile as? ArchiveEntry<ChdBinCue> else { return false }
                    return entry.getArchive() is ChdBinCue
                }
            let missingCueRom = missingRoms.first { options.shouldExtractRom($0) || options.shouldZipRom($0) }
            if let chdInputFile, let entry = chdInputFile as? ArchiveEntry<ChdBinCue>, missingCueRom != nil {
                prefixedLogger.trace("\(dat.getName()): \(game.getName()): cannot extract .cue sheets from CHDs because Igir doesn't know how to rewrite the track filenames accurately: \(entry.getArchive().getFilePath())")
            }
        }
    }

    private func hasConflictingOutputFiles(dat: any DAT, romsWithFiles: [ROMWithFiles]) -> Bool {
        if !options.shouldWrite() || romsWithFiles.count < 2 { return false }

        let outputPaths = romsWithFiles
            .map { $0.getOutputFile() }
            .filter { !($0 is any ArchiveEntryProtocol) }
            .map { $0.getFilePath() }

        let duplicateOutputPaths = outputPaths
            .filter { path in outputPaths.firstIndex(of: path) != outputPaths.lastIndex(of: path) }
            .uniqued()
            .sorted()

        if duplicateOutputPaths.isEmpty { return false }

        var hasConflict = false
        for duplicateOutput in duplicateOutputPaths {
            let conflictedInputFiles = romsWithFiles
                .filter { $0.getOutputFile().getFilePath() == duplicateOutput }
                .map { $0.getInputFile().toString() }
                .uniqued()
            if conflictedInputFiles.count > 1 {
                hasConflict = true
                var message = "\(dat.getName()): no single archive contains all necessary files, cannot \(options.writeString() ?? "write") these different input files to: \(duplicateOutput):"
                for conflictedInputFile in conflictedInputFiles {
                    message += "\n  \(conflictedInputFile)"
                }
                prefixedLogger.warn(message)
            }
        }
        return hasConflict
    }

    private static func onlyCueFilesMissingFromChd(game: Game, foundRoms: [ROM]) -> Bool {
        if game.getRoms().count < 2 || foundRoms.isEmpty { return false }

        var hasCue = false, hasBin = false, hasOther = false
        for rom in game.getRoms() {
            let romName = rom.getName().lowercased()
            if romName.hasSuffix(".cue") { hasCue = true }
            else if romName.hasSuffix(".bin") { hasBin = true }
            else { hasOther = true }
        }
        if !hasCue || !hasBin || hasOther { return false }

        let foundRomNames = Set(foundRoms.map { $0.getName() })
        return game.getRoms().allSatisfy { rom in
            foundRomNames.contains(rom.getName()) || rom.getName().lowercased().hasSuffix(".cue")
        }
    }

    private func hasExcessFiles(
        dat: any DAT, game: Game, romsWithFiles: [ROMWithFiles], indexedFiles: IndexedFiles
    ) -> Bool {
        if romsWithFiles.isEmpty { return false }

        let inputArchiveEntries: [File] = romsWithFiles.compactMap { romWithFiles in
            let rom = romWithFiles.getRom()
            let inputFile = romWithFiles.getInputFile()
            let inputArchive: (any Archive)? = {
                if let archiveFile = inputFile as? ArchiveFile { return archiveFile.getArchive() }
                if let entry = inputFile as? ArchiveEntryProtocol { return entry.getArchive() }
                return nil
            }()
            let candidates = indexedFiles.findFiles(rom: rom).filter { foundFile in
                guard foundFile.getFilePath() == inputFile.getFilePath(),
                      let foundEntry = foundFile as? ArchiveEntryProtocol,
                      let inputArchive else { return false }
                return inputArchive === foundEntry.getArchive()
            }
            return candidates.first { foundFile in
                guard let entry = foundFile as? ArchiveEntryProtocol else { return false }
                return entry.getExtractedFilePath() == rom.getName()
            } ?? candidates.first
        }.filter { $0 is ArchiveEntryProtocol || $0 is ArchiveFile }

        var seenArchivePaths = Set<String>()
        let inputArchives = inputArchiveEntries.compactMap { entry -> (any Archive)? in
            let archive: any Archive
            if let archiveFile = entry as? ArchiveFile { archive = archiveFile.getArchive() }
            else if let archiveEntry = entry as? ArchiveEntryProtocol { archive = archiveEntry.getArchive() }
            else { return nil }
            if seenArchivePaths.contains(archive.getFilePath()) { return nil }
            seenArchivePaths.insert(archive.getFilePath())
            return archive
        }

        if inputArchives.count == 1, inputArchives[0] is ChdBinCue,
           Self.onlyCueFilesMissingFromChd(game: game, foundRoms: romsWithFiles.map { $0.getRom() }) {
            return false
        }

        for inputArchive in inputArchives {
            let unusedEntries = findArchiveUnusedEntryPaths(
                archive: inputArchive, inputFiles: inputArchiveEntries, indexedFiles: indexedFiles
            )
            if !unusedEntries.isEmpty {
                prefixedLogger.trace("\(dat.getName()): \(game.getName()): cannot use '\(inputArchive.getFilePath())' as an input file, it has the excess entries:\n\(unusedEntries.map { "  \($0)" }.joined(separator: "\n"))")
                return true
            }
        }
        return false
    }

    private func findArchiveUnusedEntryPaths(
        archive: any Archive, inputFiles: [File], indexedFiles: IndexedFiles
    ) -> [any ArchiveEntryProtocol] {
        if options.shouldExtract() || options.getAllowExcessSets() { return [] }

        let usedEntryPaths = Set(
            inputFiles.compactMap { file -> String? in
                guard file.getFilePath() == archive.getFilePath(),
                      let entry = file as? ArchiveEntryProtocol,
                      entry.getArchive() === archive else { return nil }
                return entry.getExtractedFilePath()
            }
        )

        return (indexedFiles.getFilesByFilePath()[archive.getFilePath()] ?? []).compactMap { file in
            guard let entry = file as? any ArchiveEntryProtocol else { return nil }
            if entry.getArchive() !== archive { return nil }
            if archive is ChdBinCue, entry.getExtractedFilePath().lowercased().hasSuffix(".cue") {
                return nil
            }
            return usedEntryPaths.contains(entry.getExtractedFilePath()) ? nil : entry
        }
    }

    private func getOutputFile(dat: any DAT, game: Game, rom: ROM, inputFile: File) async throws -> File? {
        let outputPathParsed: OutputPath
        do {
            outputPathParsed = try OutputFactory.getPath(options: options, dat: dat, game: game, rom: rom, inputFile: inputFile)
        } catch {
            prefixedLogger.trace("\(dat.getName()): \(game.getName()): \(error)")
            return nil
        }
        let outputFilePath = outputPathParsed.format()

        var outputFileCrc32 = inputFile.getCrc32()
        var outputFileMd5 = inputFile.getMd5()
        var outputFileSha1 = inputFile.getSha1()
        var outputFileSha256 = inputFile.getSha256()
        var outputFileSize = inputFile.getSize()

        if inputFile.getFileHeader() != nil {
            outputFileCrc32 = inputFile.getCrc32WithoutHeader()
            outputFileMd5 = inputFile.getMd5WithoutHeader()
            outputFileSha1 = inputFile.getSha1WithoutHeader()
            outputFileSha256 = inputFile.getSha256WithoutHeader()
            outputFileSize = inputFile.getSizeWithoutHeader()
        }

        if inputFile.getPaddings().count == 1 {
            let desiredPadding = inputFile.getPaddings()[0]
            outputFileCrc32 = desiredPadding.getCrc32()
            outputFileMd5 = desiredPadding.getMd5()
            outputFileSha1 = desiredPadding.getSha1()
            outputFileSha256 = desiredPadding.getSha256()
            outputFileSize = desiredPadding.getPaddedSize()
        }

        if (options.shouldZipRom(rom) && !(inputFile is ArchiveFile)) ||
            (!options.shouldWrite() && inputFile is any ArchiveEntryProtocol && (inputFile as? any ArchiveEntryProtocol)?.getArchive() is Zip) {
            return try await ArchiveEntry.entryOf(ArchiveEntryProps(
                archive: Zip(outputFilePath),
                entryPath: outputPathParsed.entryPath,
                size: outputFileSize,
                crc32: outputFileCrc32,
                md5: outputFileMd5,
                sha1: outputFileSha1,
                sha256: outputFileSha256
            ))
        }

        return try await File.fileOf(FileProps(
            filePath: outputFilePath,
            size: outputFileSize,
            crc32: outputFileCrc32,
            md5: outputFileMd5,
            sha1: outputFileSha1,
            sha256: outputFileSha256
        ))
    }

    private func generateWriteCandidates(
        dat: any DAT, game: Game, foundRomsWithFiles: [ROMWithFiles]
    ) async throws -> [WriteCandidate] {
        let regions: [String?] = game.getRegions().isEmpty ? [nil] : game.getRegions().map { Optional($0) }
        let explodedGames = regions.flatMap { region in
            let languages: [String?] = game.getLanguages().isEmpty ? [nil] : game.getLanguages().map { Optional($0) }
            return languages.flatMap { language in
                let categories: [String?] = game.getCategories().isEmpty ? [nil] : game.getCategories().map { Optional($0) }
                return categories.map { category in
                    game.withProps(GameProps(
                        categories: category == nil ? [] : [category!],
                        region: region,
                        language: language
                    ))
                }
            }
        }

        var writeCandidates: [WriteCandidate] = []
        for explodedGame in explodedGames {
            var romWithFilesList: [ROMWithFiles] = []
            for romWithFiles in foundRomsWithFiles {
                guard let outputFile = try await getOutputFile(
                    dat: dat, game: explodedGame, rom: romWithFiles.getRom(), inputFile: romWithFiles.getInputFile()
                ) else { continue }
                romWithFilesList.append(ROMWithFiles(
                    rom: romWithFiles.getRom(),
                    inputFile: romWithFiles.getInputFile(),
                    outputFile: outputFile
                ))
            }
            writeCandidates.append(WriteCandidate(game: explodedGame, romsWithFiles: romWithFilesList))
        }

        var seenHashes = Set<String>()
        return writeCandidates.filter { candidate in
            let hash = candidate.hashCode()
            if seenHashes.contains(hash) { return false }
            seenHashes.insert(hash)
            return true
        }
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
