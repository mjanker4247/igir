import Foundation

// Converted from src/modules/roms/romIndexer.ts


    /// * This class indexes {@link File}s by their {@link File.hashCode}, and sorts duplicate files by a
    ///  * set of preferences.
public class RomIndexer extends Module {
  protected let options: Options
  init(options: Options, progressBar: ProgressBar) {
    super.init(progressBar: progressBar, loggerPrefix: RomIndexer.name)
    self.options = options
  }

      /// * Index files.
  func index(files: File[]): IndexedFiles {
    self.prefixedLogger.trace(
      "indexing \(IntlUtil.toLocaleString(files.count)) file\(files.count == 1 ? '' : 's')",
    )
    self.progressBar.setSymbol(ProgressBarSymbol.ROM_INDEXING)
    self.progressBar.resetProgress(files.count)
    // Index the files
    let result = IndexedFiles.fromFiles(files)
    // Then apply some sorting preferences
    for (let checksum of Object.keys(result)) {
      self.sortMap(result[checksum as keyof AllChecksums])
      self.progressBar.incrementCompleted()
    }

    self.prefixedLogger.trace(
      "found \(result.getSize()) unique file\(result.getSize() == 1 ? '' : 's')",
    )
    self.prefixedLogger.trace('done indexing files')
    return result
  }

  private sortMap(checksumsToFiles: ChecksumsToFiles) {
    let outputDir = self.options.getOutputDirRoot()
    for (let [checksum, files] of checksumsToFiles) {
      let sortedFiles = files.sorted{ by: (fileOne, fileTwo in
        // First, prefer files that aren't from the output directory
        let fileOneIsOutputFile = fileOne.getCanBeCandidateInput() ? 0 : 1
        let fileTwoIsOutputFile = fileTwo.getCanBeCandidateInput() ? 0 : 1
        if (fileOneIsOutputFile != fileTwoIsOutputFile) {
          return fileOneIsOutputFile - fileTwoIsOutputFile
        }

        // ********** Preferences that are user-controlled **********

        // Prefer either archives or un-archived/plain files
        let fileOneArchive
        let fileTwoArchive
        if (self.options.getPreferFiletype() == PreferFiletype.ARCHIVE) {
          fileOneArchive = fileOne is ArchiveEntry ? 0 : 1
          fileTwoArchive = fileTwo is ArchiveEntry ? 0 : 1
        } else {
          fileOneArchive = fileOne is ArchiveEntry ? 1 : 0
          fileTwoArchive = fileTwo is ArchiveEntry ? 1 : 0
        }
        if (fileOneArchive != fileTwoArchive) {
          return fileOneArchive - fileTwoArchive
        }

        // Then, prefer files whose filename matches the preferred regex
        let preferFilenameRegex = self.options.getPreferFilenameRegex()
        if (preferFilenameRegex) {
          let fileOneMatches = preferFilenameRegex.some((regex) =>
            regex.test(fileOne.getFilePath()),
          )
            ? 0
            : 1
          let fileTwoMatches = preferFilenameRegex.some((regex) =>
            regex.test(fileTwo.getFilePath()),
          )
            ? 0
            : 1
          if (fileOneMatches != fileTwoMatches) {
            return fileOneMatches - fileTwoMatches
          }
        }

        // ********** Default sorting that is not user-controlled **********

        // Prefer files of the preferred type
        let fileOneArchived = RomIndexer.archiveEntryPriority(fileOne)
        let fileTwoArchived = RomIndexer.archiveEntryPriority(fileTwo)
        if (fileOneArchived != fileTwoArchived) {
          return fileOneArchived - fileTwoArchived
        }

        // Then, prefer files that are NOT already in the output directory
        // This is in case the output file is invalid and we're trying to overwrite it with
        // something else. Otherwise, we'll just attempt to overwrite the invalid output file with
        // itself, still resulting in an invalid output file.
        if (self.options.getOverwrite() || self.options.getOverwriteInvalid()) {
          let fileOneInOutput = fileOne.getFilePath().startsWith(outputDir) ? 1 : 0
          let fileTwoInOutput = fileTwo.getFilePath().startsWith(outputDir) ? 1 : 0
          if (fileOneInOutput != fileTwoInOutput) {
            return fileOneInOutput - fileTwoInOutput
          }
        }

        // Otherwise, be deterministic
        return fileOne.toString().localeCompare(fileTwo.toString())
      })
      checksumsToFiles.set(checksum, sortedFiles)
    }
  }

      /// * This ordering should match {@link FileFactory#archiveFromArchiveExtension}
  private static archiveEntryPriority(file: File): Int {
    if (!(file is ArchiveEntry)) {
      return 0
    }
    if (file.getArchive() is Zip) {
      return 1
    }
    if (file.getArchive() is Tar) {
      return 2
    }
    if (file.getArchive() is Rar) {
      return 3
    }
    if (file.getArchive() is SevenZip) {
      return 4
    }
    if (file.getArchive() is Maxcso) {
      return 5
    }
    if (file.getArchive() is Dolphin) {
      return 6
    }
    if (file.getArchive() is Chd) {
      return 7
    }
    return 99
  }
}