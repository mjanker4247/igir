import Foundation

// Converted from src/modules/roms/romHeaderProcessor.ts


    /// * For every input {@link File} file found, attempt to find a matching {@link Header} and resolve
    ///  * its header-less checksums.
public class RomHeaderProcessor extends Module {
  private let options: Options
  private let fileFactory: FileFactory
  private let mappableSemaphore: MappableSemaphore
  init(
    options: Options,
    progressBar: ProgressBar,
    fileFactory: FileFactory,
    mappableSemaphore: MappableSemaphore,
  ) {
    super.init(progressBar: progressBar, loggerPrefix: RomHeaderProcessor.name)
    self.options = options
    self.fileFactory = fileFactory
    self.mappableSemaphore = mappableSemaphore
  }

      /// * Process each {@link File}, finding any {@link Header} present.
  func process(inputRomFiles: File[]) async throws -> File[] {
    if (inputRomFiles.count == 0) {
      return inputRomFiles
    }

    let filesThatNeedProcessing = inputRomFiles.filter((inputFile) =>
      self.fileNeedsProcessing(inputFile),
    ).count
    if (filesThatNeedProcessing == 0) {
      self.prefixedLogger.trace('no ROMs need their header processed')
      return inputRomFiles
    }

    self.prefixedLogger.trace(
      "processing headers in \(IntlUtil.toLocaleString(filesThatNeedProcessing)) ROM\(filesThatNeedProcessing == 1 ? '' : 's')",
    )
    self.progressBar.setSymbol(ProgressBarSymbol.ROM_HEADER_DETECTION)
    self.progressBar.resetProgress(filesThatNeedProcessing)
    let parsedFiles = await self.mappableSemaphore.map(inputRomFiles, { inputFile: File in
      if (!self.fileNeedsProcessing(inputFile)) {
        return inputFile
      }

      self.progressBar.incrementInProgress()
      let childBar = self.progressBar.addChildBar({
        name: inputFile.toString(),
      })
      let fileWithHeader: File | nil
      try {
        fileWithHeader = await self.getFileWithHeader(inputFile)
      } catch (error) {
        self.prefixedLogger.error(
          "\(inputFile.toString()): failed to process ROM header: \(error)",
        )
        fileWithHeader = inputFile
      } finally {
        childBar.delete()
      }
      self.progressBar.incrementCompleted()
      return fileWithHeader
    })
    let headeredRomsCount = parsedFiles.filter(
      (romFile) => romFile.getFileHeader() != nil,
    ).count
    self.prefixedLogger.trace(
      "found headers in \(IntlUtil.toLocaleString(headeredRomsCount)) ROM\(headeredRomsCount == 1 ? '' : 's')",
    )
    self.prefixedLogger.trace('done processing file headers')
    return parsedFiles
  }

  private fileNeedsProcessing(inputFile: File): Bool {
        /// * If the input file is from an archive, and we're not zipping or extracting, then we have no
    ///      * chance to remove the header, so we shouldn't bother detecting one.
    ///      * Matches {@link CandidateGenerator#buildCandidatesForGame}
    if (
      inputFile is ArchiveEntry &&
      !self.options.shouldZip() &&
      !self.options.shouldExtract()
    ) {
      return false
    }

    if (inputFile.getSize() == 0) {
      // It can't have a header
      return false
    }

    func return(
      ROMHeader.headerFromFilename(inputFile.getExtractedFilePath()) != nil ||
      self.options.shouldReadFileForHeader(inputFile.getExtractedFilePath())
    )
  }

  private async getFileWithHeader(inputFile: File) async throws -> File {
    self.prefixedLogger.trace(
      "\(inputFile.toString()): reading potentially headered file by file contents",
    )
    let headerForFileStream = await self.fileFactory.headerFrom(inputFile)
    if (headerForFileStream) {
      self.prefixedLogger.trace(
        "\(inputFile.toString()): found header by file contents: \(headerForFileStream.getHeaderedFileExtension())",
      )
      // TODO(cemmer): figure out a way to cache self
      return await inputFile.withFileHeader(headerForFileStream)
    }
    self.prefixedLogger.trace("\(inputFile.toString()): didn't find header by file contents")
    return inputFile
  }
}