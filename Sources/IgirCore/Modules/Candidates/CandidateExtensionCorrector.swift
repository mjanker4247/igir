import Foundation

/// Correct output file extensions when DAT ROM names are missing or fix-extension is enabled.
public final class CandidateExtensionCorrector: Module {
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
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateExtensionCorrector.self))
    }

    public func correct(dat: any DAT, candidates: [WriteCandidate]) async throws -> [WriteCandidate] {
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to correct extensions for")
            return candidates
        }

        let romsThatNeedCorrecting = candidates
            .flatMap { $0.getRomsWithFiles() }
            .filter { romNeedsCorrecting($0) }
            .count

        guard romsThatNeedCorrecting > 0 else {
            prefixedLogger.trace("\(dat.getName()): no output files need their extension corrected")
            return candidates
        }

        prefixedLogger.trace(
            "\(dat.getName()): correcting \(IntlUtil.toLocaleString(romsThatNeedCorrecting)) output file extension\(romsThatNeedCorrecting == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.candidateExtensionCorrection)
        progressBar.resetProgress(romsThatNeedCorrecting)

        let correctedCandidates = try await correctExtensions(dat: dat, candidates: candidates)
        prefixedLogger.trace("\(dat.getName()): done correcting output file extensions")
        return correctedCandidates
    }

    private func romNeedsCorrecting(_ romWithFiles: ROMWithFiles) -> Bool {
        if romWithFiles.getInputFile() is ZeroSizeFile { return false }
        if romWithFiles.getRom().getName().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }

        let inputFile = romWithFiles.getInputFile()
        if inputFile is ArchiveEntry<Chd> {
            return false
        }

        if options.getFixExtension() == .always { return true }
        if options.getFixExtension() == .auto,
           !options.shouldDir2Dat(),
           (!options.usingDats() || romWithFiles.getRom().getName().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
            return true
        }
        return false
    }

    private func correctExtensions(dat: any DAT, candidates: [WriteCandidate]) async throws -> [WriteCandidate] {
        try await withThrowingTaskGroup(of: (Int, WriteCandidate).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask {
                    let correctedRoms = try await withThrowingTaskGroup(of: (Int, ROMWithFiles).self) { romGroup in
                        for (romIndex, romWithFiles) in candidate.getRomsWithFiles().enumerated() {
                            romGroup.addTask {
                                let correctedRom = try await self.buildCorrectedRom(
                                    dat: dat,
                                    candidate: candidate,
                                    romWithFiles: romWithFiles
                                )
                                return (romIndex, romWithFiles.withRom(correctedRom))
                            }
                        }
                        var romResults = Array<ROMWithFiles?>(repeating: nil, count: candidate.getRomsWithFiles().count)
                        for try await (romIndex, romWithFiles) in romGroup {
                            romResults[romIndex] = romWithFiles
                        }
                        return romResults.compactMap { $0 }
                    }
                    .uniqued(by: { $0.getRom().hashCode() })

                    let correctedGame = candidate.getGame().withProps(GameProps(
                        roms: correctedRoms.map { $0.getRom() }
                    ))

                    let correctedOutputPaths = try correctedRoms.map { romWithFiles in
                        let correctedOutputPath = try OutputFactory.getPath(
                            options: self.options,
                            dat: dat,
                            game: correctedGame,
                            rom: romWithFiles.getRom(),
                            inputFile: romWithFiles.getInputFile()
                        )
                        var correctedOutputFile = romWithFiles.getOutputFile().withFilePath(correctedOutputPath.format())
                        if let entry = correctedOutputFile as? ArchiveEntry<Zip> {
                            correctedOutputFile = entry.withEntryPath(correctedOutputPath.entryPath)
                        }
                        return romWithFiles.withOutputFile(correctedOutputFile)
                    }

                    return (index, candidate.withGame(correctedGame).withRomsWithFiles(correctedOutputPaths))
                }
            }

            var output = Array<WriteCandidate?>(repeating: nil, count: candidates.count)
            for try await (index, candidate) in group {
                output[index] = candidate
            }
            return output.compactMap { $0 }
        }
    }

    private func buildCorrectedRom(
        dat: any DAT,
        candidate: WriteCandidate,
        romWithFiles: ROMWithFiles
    ) async throws -> ROM {
        var correctedRom = romWithFiles.getRom()

        if correctedRom.getName().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let romWithFilesIdx = candidate.getRomsWithFiles().firstIndex {
                $0.getRom().hashCode() == romWithFiles.getRom().hashCode()
                    && $0.getInputFile().getFilePath() == romWithFiles.getInputFile().getFilePath()
            } ?? 0
            let suffix = candidate.getRomsWithFiles().count > 1 ? " (File \(romWithFilesIdx + 1))" : ""
            correctedRom = correctedRom.withName("\(candidate.getGame().getName())\(suffix).rom")
        }

        guard romNeedsCorrecting(romWithFiles) else { return correctedRom }

        let initialRom = correctedRom
        return try await readerSemaphore.runExclusive {
            progressBar.incrementInProgress(1)
            prefixedLogger.trace(
                "\(dat.getName()): \(candidate.getName()): determining correct ROM extension for: \(romWithFiles.getInputFile())"
            )
            let childBar = progressBar.addChildBar(options: SingleBarOptions(name: romWithFiles.getInputFile().toString()))
            defer { childBar.delete() }

            var result = initialRom
            if let correctedRomName = try await correctFromFileSignature(
                dat: dat,
                correctedRom: result,
                inputFile: romWithFiles.getInputFile()
            ) {
                if correctedRomName != result.getName() {
                    result = result.withName(correctedRomName)
                    prefixedLogger.trace(
                        "\(dat.getName()): \(candidate.getName()): found correct ROM extension: \((correctedRomName as NSString).lastPathComponent)"
                    )
                }
            } else {
                prefixedLogger.trace("\(dat.getName()): \(candidate.getName()): didn't find correct ROM extension")
            }

            progressBar.incrementCompleted(1)
            return result
        }
    }

    private func correctFromFileSignature(dat: any DAT, correctedRom: ROM, inputFile: File) async throws -> String? {
        let fileSignature: FileSignature?
        do {
            fileSignature = try await fileFactory.signatureFrom(inputFile)
        } catch {
            prefixedLogger.error(
                "\(dat.getName()): failed to correct file extension for '\(inputFile)': \(error)"
            )
            fileSignature = nil
        }

        if let fileSignature {
            let extensionPattern = try NSRegularExpression(pattern: #"\.[a-zA-Z0-9]+$"#)
            let romName = correctedRom.getName()
            let oldExtension = extensionPattern.firstMatch(in: romName, range: NSRange(romName.startIndex..., in: romName))
                .flatMap { Range($0.range, in: romName) }
                .map { String(romName[$0]) }

            var newExtension = fileSignature.getExtension()
            if let oldExtension, oldExtension.range(of: "[A-Z]", options: .regularExpression) != nil,
               oldExtension.range(of: "[a-z]", options: .regularExpression) == nil {
                newExtension = newExtension.uppercased()
            }

            let baseName = extensionPattern.stringByReplacingMatches(
                in: romName,
                range: NSRange(romName.startIndex..., in: romName),
                withTemplate: ""
            )
            return baseName + newExtension
        }

        if !(inputFile is any ArchiveEntryProtocol) {
            let dotSplit = correctedRom.getName().split(separator: ".")
            if let archiveIndex = dotSplit.indices.first(where: { idx in
                FileFactory.isExtensionArchive(dotSplit.prefix(idx + 1).joined(separator: "."))
            }) {
                let archiveExtension = dotSplit[archiveIndex...].joined(separator: ".")
                prefixedLogger.warn(
                    "\(dat.getName()): \(inputFile): file is not a \(archiveExtension) archive, but the correct extension isn't known"
                )
            }
        }

        return nil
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
