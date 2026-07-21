import Foundation

/// For every input file found, attempt to find any ROM padding present and resolve its padded checksums.
public final class RomTrimProcessor: Module {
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
        super.init(progressBar: progressBar, loggerPrefix: String(describing: RomTrimProcessor.self))
    }

    /// Process each file, finding any padding present.
    public func process(_ inputRomFiles: [File]) async throws -> [File] {
        guard !inputRomFiles.isEmpty else { return inputRomFiles }

        guard options.usingDats() else {
            // We don't care about detecting trimming if we're not matching to a DAT
            return inputRomFiles
        }

        let filesThatNeedProcessing = inputRomFiles.filter { fileNeedsProcessing($0) }.count
        guard filesThatNeedProcessing > 0 else {
            prefixedLogger.trace("no ROMs can be trimmed")
            return inputRomFiles
        }

        prefixedLogger.trace(
            "processing trimming in \(IntlUtil.toLocaleString(inputRomFiles.count)) ROM\(inputRomFiles.count == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.romTrimmingDetection)
        progressBar.resetProgress(filesThatNeedProcessing)

        let parsedFiles = try await mappableSemaphore.map(inputRomFiles) { inputFile in
            guard self.fileNeedsProcessing(inputFile) else { return inputFile }

            self.progressBar.incrementInProgress(1)
            let childBar = self.progressBar.addChildBar(options: SingleBarOptions(
                name: inputFile.toString(),
                total: inputFile.getSize(),
                progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
            ))

            let fileWithTrimming: File
            do {
                fileWithTrimming = try await self.getFile(inputFile, progressBar: childBar)
            } catch {
                self.prefixedLogger.error(
                    "\(inputFile.toString()): failed to process ROM trimming: \(error)"
                )
                fileWithTrimming = inputFile
            }
            childBar.delete()
            self.progressBar.incrementCompleted(1)

            return fileWithTrimming
        }

        let trimmedRomsCount = parsedFiles.filter { !$0.getPaddings().isEmpty }.count
        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(trimmedRomsCount)) trimmed ROM\(trimmedRomsCount == 1 ? "" : "s")"
        )

        prefixedLogger.trace("done processing file trimming")
        return parsedFiles
    }

    private func fileNeedsProcessing(_ inputFile: File) -> Bool {
        if options.shouldReadFileForTrimming(inputFile.getFilePath()) {
            return true
        }

        if options.getTrimScanFiles() == .never {
            return false
        }

        if !(inputFile is any ArchiveEntryProtocol),
           options.getTrimScanFiles() == .always {
            return true
        }

        if (inputFile is any ArchiveEntryProtocol
            || FileFactory.isExtensionArchive(inputFile.getFilePath())),
           !options.getTrimScanArchives() {
            return false
        }

        // Is a power of two, so it isn't trimmed
        let size = inputFile.getSize()
        return !(size == 0 || (size & (size - 1)) == 0)
    }

    private func getFile(_ inputFile: File, progressBar: ProgressBar) async throws -> File {
        if options.getTrimScanFiles() == .auto,
           !options.shouldReadFileForTrimming(inputFile.getFilePath()) {
            let fileSignature = try await fileFactory.signatureFrom(inputFile) { progress, total in
                progressBar.setCompleted(progress)
                if let total {
                    progressBar.setTotal(total)
                }
            }
            if fileSignature?.getCanBeTrimmed() != true {
                // This file isn't known to be trimmable
                return inputFile
            }
        }

        let paddings = try await fileFactory.paddingsFrom(inputFile) { progress, _ in
            progressBar.setCompleted(progress)
        }
        if paddings.isEmpty {
            // This file isn't trimmed
            return inputFile
        }

        return inputFile.withPaddings(paddings)
    }
}
