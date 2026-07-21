import Foundation

/// For every input file found, attempt to find a matching header and resolve its header-less checksums.
public final class RomHeaderProcessor: Module {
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
        super.init(progressBar: progressBar, loggerPrefix: String(describing: RomHeaderProcessor.self))
    }

    /// Process each file, finding any header present.
    public func process(_ inputRomFiles: [File]) async throws -> [File] {
        guard !inputRomFiles.isEmpty else { return inputRomFiles }

        let filesThatNeedProcessing = inputRomFiles.filter { fileNeedsProcessing($0) }.count
        guard filesThatNeedProcessing > 0 else {
            prefixedLogger.trace("no ROMs need their header processed")
            return inputRomFiles
        }

        prefixedLogger.trace(
            "processing headers in \(IntlUtil.toLocaleString(filesThatNeedProcessing)) ROM\(filesThatNeedProcessing == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.romHeaderDetection)
        progressBar.resetProgress(filesThatNeedProcessing)

        let parsedFiles = try await mappableSemaphore.map(inputRomFiles) { inputFile in
            guard self.fileNeedsProcessing(inputFile) else { return inputFile }

            self.progressBar.incrementInProgress(1)
            let childBar = self.progressBar.addChildBar(options: SingleBarOptions(
                name: inputFile.toString()
            ))

            let fileWithHeader: File
            do {
                fileWithHeader = try await self.getFileWithHeader(inputFile)
            } catch {
                self.prefixedLogger.error(
                    "\(inputFile.toString()): failed to process ROM header: \(error)"
                )
                fileWithHeader = inputFile
            }
            childBar.delete()
            self.progressBar.incrementCompleted(1)

            return fileWithHeader
        }

        let headeredRomsCount = parsedFiles.filter { $0.getFileHeader() != nil }.count
        prefixedLogger.trace(
            "found headers in \(IntlUtil.toLocaleString(headeredRomsCount)) ROM\(headeredRomsCount == 1 ? "" : "s")"
        )

        prefixedLogger.trace("done processing file headers")
        return parsedFiles
    }

    private func fileNeedsProcessing(_ inputFile: File) -> Bool {
        /**
         If the input file is from an archive, and we're not zipping or extracting, then we have no
         chance to remove the header, so we shouldn't bother detecting one.
         Matches CandidateGenerator.buildCandidatesForGame
         */
        if inputFile is any ArchiveEntryProtocol,
           !options.shouldZip(),
           !options.shouldExtract() {
            return false
        }

        if inputFile.getSize() == 0 {
            return false
        }

        return ROMHeader.headerFromFilename(inputFile.getExtractedFilePath()) != nil
            || options.shouldReadFileForHeader(inputFile.getExtractedFilePath())
    }

    private func getFileWithHeader(_ inputFile: File) async throws -> File {
        prefixedLogger.trace(
            "\(inputFile.toString()): reading potentially headered file by file contents"
        )
        if let headerForFileStream = try await fileFactory.headerFrom(inputFile) {
            prefixedLogger.trace(
                "\(inputFile.toString()): found header by file contents: \(headerForFileStream.getHeaderedFileExtension())"
            )
            return try await inputFile.withFileHeader(headerForFileStream)
        }
        prefixedLogger.trace("\(inputFile.toString()): didn't find header by file contents")
        return inputFile
    }
}
