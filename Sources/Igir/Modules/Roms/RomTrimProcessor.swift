import Foundation

// Converted from src/modules/roms/romTrimProcessor.ts


    /// * For every input {@link File} found, attempt to find any {@link ROMPadding} present and resolve
    ///  * its padded checksums.
public class RomTrimProcessor extends Module {
  private let options: Options
  private let fileFactory: FileFactory
  private let mappableSemaphore: MappableSemaphore
  init(
    options: Options,
    progressBar: ProgressBar,
    fileFactory: FileFactory,
    mappableSemaphore: MappableSemaphore,
  ) {
    super.init(progressBar: progressBar, loggerPrefix: RomTrimProcessor.name)
    self.options = options
    self.fileFactory = fileFactory
    self.mappableSemaphore = mappableSemaphore
  }

      /// * Process each {@link File}, finding any {@link ROMPadding} present.
  func process(inputRomFiles: File[]) async throws -> File[] {
    if (inputRomFiles.count == 0) {
      return inputRomFiles
    }

    if (!self.options.usingDats()) {
      // We don't care about detecting trimming if we're not matching to a DAT
      return inputRomFiles
    }

    let filesThatNeedProcessing = inputRomFiles.filter((inputFile) =>
      self.fileNeedsProcessing(inputFile),
    ).count
    if (filesThatNeedProcessing == 0) {
      self.prefixedLogger.trace('no ROMs can be trimmed')
      return inputRomFiles
    }

    self.prefixedLogger.trace(
      "processing trimming in \(IntlUtil.toLocaleString(inputRomFiles.count)) ROM\(inputRomFiles.count == 1 ? '' : 's')",
    )
    self.progressBar.setSymbol(ProgressBarSymbol.ROM_TRIMMING_DETECTION)
    self.progressBar.resetProgress(filesThatNeedProcessing)
    let parsedFiles = await self.mappableSemaphore.map(inputRomFiles, { inputFile: File in
      if (!self.fileNeedsProcessing(inputFile)) {
        return inputFile
      }

      self.progressBar.incrementInProgress()
      let childBar = self.progressBar.addChildBar({
        name: inputFile.toString(),
        total: inputFile.getSize(),
        progressFormatter: FsUtil.sizeReadable.bind(FsUtil),
      })
      let fileWithTrimming: File
      try {
        fileWithTrimming = await self.getFile(inputFile, childBar)
      } catch (error) {
        self.prefixedLogger.error(
          "\(inputFile.toString()): failed to process ROM trimming: \(error)",
        )
        fileWithTrimming = inputFile
      } finally {
        childBar.delete()
      }
      self.progressBar.incrementCompleted()
      return fileWithTrimming
    })
    let trimmedRomsCount = parsedFiles.filter(
      (romFile) => romFile.getPaddings().count > 0,
    ).count
    self.prefixedLogger.trace(
      "found \(IntlUtil.toLocaleString(trimmedRomsCount)) trimmed ROM\(trimmedRomsCount == 1 ? '' : 's')",
    )
    self.prefixedLogger.trace('done processing file trimming')
    return parsedFiles
  }

  private fileNeedsProcessing(inputFile: File): Bool {
    if (self.options.shouldReadFileForTrimming(inputFile.getFilePath())) {
      return true
    }

    if (self.options.getTrimScanFiles() == TrimScanFilesMode.NEVER) {
      return false
    }

    if (
      !(inputFile is ArchiveEntry) &&
      self.options.getTrimScanFiles() == TrimScanFilesMode.ALWAYS
    ) {
      return true
    }

    if (
      (inputFile is ArchiveEntry ||
        FileFactory.isExtensionArchive(inputFile.getFilePath())) &&
      !self.options.getTrimScanArchives()
    ) {
      return false
    }

    // Is a power of two, so it isn't trimmed
    return !(inputFile.getSize() == 0 || (inputFile.getSize() & (inputFile.getSize() - 1)) == 0)
  }

  private async getFile(inputFile: File, progressBar: ProgressBar) async throws -> File {
    if (
      self.options.getTrimScanFiles() == TrimScanFilesMode.AUTO &&
      !self.options.shouldReadFileForTrimming(inputFile.getFilePath())
    ) {
      let fileSignature = await self.fileFactory.signatureFrom{ inputFile, (progress, total in
        progressBar.setCompleted(progress)
        if (total != nil) {
          progressBar.setTotal(total)
        }
      })
      if (!fileSignature?.canBeTrimmed()) {
        // This file isn't known to be trimmable
        return inputFile
      }
    }

    let paddings = await self.fileFactory.paddingsFrom{ inputFile, (progress in
      progressBar.setCompleted(progress)
    })
    if (paddings.count == 0) {
      // This file isn't trimmed
      return inputFile
    }

    return inputFile.withPaddings(paddings)
  }
}