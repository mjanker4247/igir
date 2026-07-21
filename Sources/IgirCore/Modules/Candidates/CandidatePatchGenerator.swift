import Foundation

/// For each patch that matches a ROM, generate a new game and write candidate.
public final class CandidatePatchGenerator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidatePatchGenerator.self))
    }

    public func generate(dat: any DAT, candidates: [WriteCandidate], patches: [Patch]) -> [WriteCandidate] {
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to make patched candidates for")
            return candidates
        }

        guard !patches.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no patches to make patched candidates for")
            return candidates
        }

        prefixedLogger.trace("\(dat.getName()): generating patched candidates")
        progressBar.setSymbol(ProgressBarSymbol.candidatePatching)
        progressBar.resetProgress(candidates.count)

        let crcToPatches = Self.indexPatchesByCrcBefore(patches)
        prefixedLogger.trace(
            "\(dat.getName()): found patches for \(IntlUtil.toLocaleString(crcToPatches.count)) unique CRC32s"
        )

        let patchedCandidates = build(dat: dat, candidates: candidates, crcToPatches: crcToPatches)
        let patchedCandidateCount = options.getPatchOnly()
            ? patchedCandidates.count
            : patchedCandidates.count - candidates.count
        prefixedLogger.trace(
            "\(dat.getName()): done generating \(IntlUtil.toLocaleString(patchedCandidateCount)) patched candidate\(patchedCandidateCount == 1 ? "" : "s")"
        )
        return patchedCandidates
    }

    private static func indexPatchesByCrcBefore(_ patches: [Patch]) -> [String: [Patch]] {
        patches.reduce(into: [String: [Patch]]()) { map, patch in
            let key = patch.getCrcBefore().lowercased()
            map[key, default: []].append(patch)
        }
    }

    private func build(
        dat: any DAT,
        candidates: [WriteCandidate],
        crcToPatches: [String: [Patch]]
    ) -> [WriteCandidate] {
        if options.getPatchOnly() {
            prefixedLogger.trace("\(dat.getName()): only returning patched candidates")
        }

        return candidates.flatMap { unpatchedCandidate in
            let patched = buildPatchedCandidates(
                dat: dat,
                unpatchedCandidate: unpatchedCandidate,
                crcToPatches: crcToPatches
            )
            if options.getPatchOnly() {
                return patched
            }
            return [unpatchedCandidate] + patched
        }
    }

    private func buildPatchedCandidates(
        dat: any DAT,
        unpatchedCandidate: WriteCandidate,
        crcToPatches: [String: [Patch]]
    ) -> [WriteCandidate] {
        if unpatchedCandidate.getRomsWithFiles().contains(where: { romWithFiles in
            romWithFiles.getInputFile() is ArchiveFile && !options.shouldZipRom(romWithFiles.getRom())
        }) {
            return []
        }

        let candidatePatches = unpatchedCandidate.getRomsWithFiles().flatMap { romWithFiles -> [Patch] in
            let inputFile = romWithFiles.getInputFile()
            if let archiveFile = inputFile as? ArchiveFile {
                guard let entryCrc32 = archiveFile.getArchiveEntry().getCrc32()?.lowercased() else { return [] }
                return crcToPatches[entryCrc32] ?? []
            }
            guard let inputFileCrc32 = inputFile.getCrc32()?.lowercased() else { return [] }
            return crcToPatches[inputFileCrc32] ?? []
        }

        guard !candidatePatches.isEmpty else { return [] }

        return candidatePatches.map { patch in
            let patchedRomName = patch.getRomName()
            let romsWithFiles = unpatchedCandidate.getRomsWithFiles().map { romWithFiles in
                buildPatchedRomWithFiles(
                    dat: dat,
                    unpatchedCandidate: unpatchedCandidate,
                    romWithFiles: romWithFiles,
                    patch: patch,
                    patchedRomName: patchedRomName
                )
            }

            let gameName = (unpatchedCandidate.getGame().getName().replacingOccurrences(of: "\\", with: "/") as NSString)
                .deletingLastPathComponent
            let patchedGameName = gameName.isEmpty
                ? patchedRomName
                : (gameName as NSString).appendingPathComponent(patchedRomName)
            let patchedGame = unpatchedCandidate.getGame().withProps(GameProps(name: patchedGameName))
            return WriteCandidate(game: patchedGame, romsWithFiles: romsWithFiles)
        }
    }

    private func buildPatchedRomWithFiles(
        dat: any DAT,
        unpatchedCandidate: WriteCandidate,
        romWithFiles: ROMWithFiles,
        patch: Patch,
        patchedRomName: String
    ) -> ROMWithFiles {
        var rom = romWithFiles.getRom()
        var inputFile = romWithFiles.getInputFile()
        var outputFile = romWithFiles.getOutputFile()

        if let archiveFile = inputFile as? ArchiveFile {
            let archiveEntry = archiveFile.getArchiveEntry()
            inputFile = archiveEntry as! File
            if let entry = archiveEntry as? ArchiveEntry<Zip> {
                outputFile = entry.withProps(ArchiveEntryProps(
                    archive: Zip(outputFile.getFilePath()),
                    entryPath: entry.getEntryPath()
                ))
            }
        }

        if patch.getCrcBefore().lowercased() == rom.getCrc32()?.lowercased() {
            inputFile = inputFile.withPatch(patch)

            let extPattern = try! NSRegularExpression(pattern: #"[^.]+((\.[a-zA-Z0-9]+)+)$"#)
            let romName = rom.getName()
            let extMatch = extPattern.firstMatch(in: romName, range: NSRange(romName.startIndex..., in: romName))
            let extensionSuffix: String
            if let extMatch, let range = Range(extMatch.range(at: 1), in: romName) {
                extensionSuffix = String(romName[range])
            } else {
                extensionSuffix = ""
            }
            let extractedFileName = patchedRomName + extensionSuffix

            if let outputEntry = outputFile as? ArchiveEntry<Zip>,
               let zipArchive = outputEntry.getArchive() as? Zip {
                let archivePath = (outputEntry.getFilePath() as NSString).deletingLastPathComponent
                let newArchivePath = (archivePath as NSString)
                    .appendingPathComponent(patchedRomName + outputEntry.getArchive().getExtension())
                outputFile = outputEntry.withProps(ArchiveEntryProps(
                    archive: zipArchive.withFilePath(newArchivePath),
                    entryPath: unpatchedCandidate.getRomsWithFiles().count == 1
                        ? extractedFileName
                        : outputEntry.getEntryPath(),
                    size: patch.getSizeAfter(),
                    crc32: patch.getCrcAfter(),
                    md5: nil,
                    sha1: nil,
                    sha256: nil
                ))
            } else {
                let dirName = (outputFile.getFilePath() as NSString).deletingLastPathComponent
                outputFile = outputFile
                    .withFilePath((dirName as NSString).appendingPathComponent(extractedFileName))
                    .withProps(FileProps(
                        filePath: (dirName as NSString).appendingPathComponent(extractedFileName),
                        size: patch.getSizeAfter(),
                        crc32: patch.getCrcAfter()
                    ))
            }

            let romDir = (rom.getName().replacingOccurrences(of: "/", with: "/") as NSString).deletingLastPathComponent
            let newRomName = romDir.isEmpty
                ? (outputFile.getExtractedFilePath() as NSString).lastPathComponent
                : (romDir as NSString).appendingPathComponent((outputFile.getExtractedFilePath() as NSString).lastPathComponent)
            rom = ROM(ROMProps(name: newRomName, size: outputFile.getSize(), crc32: outputFile.getCrc32()))

            prefixedLogger.trace(
                "\(dat.getName()): \(inputFile): patch candidate generated: \(outputFile)"
            )
        }

        return ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: outputFile)
    }
}
