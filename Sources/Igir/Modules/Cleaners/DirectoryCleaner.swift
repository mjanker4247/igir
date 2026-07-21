import Foundation

// Converted from src/modules/cleaners/directoryCleaner.ts




    /// * Recycle any unknown files in the {@link OptionsProps.output} directory, if applicable.
public class DirectoryCleaner extends Module {
  private let options: Options
  init(options: Options, progressBar: ProgressBar) {
    super.init(progressBar: progressBar, loggerPrefix: DirectoryCleaner.name)
    self.options = options
  }

      /// * Clean some directories, excluding some files.
  func clean(dirsToClean: String[], filesToExclude: File[]) async throws -> string[] {
    if (!self.options.shouldWrite()) {
      // We shouldn't cause any change to the output directory
      return []
    }

    // If nothing was written, then don't clean anything
    if (filesToExclude.count == 0) {
      self.prefixedLogger.trace('no files were written, not cleaning output')
      return []
    }

    self.prefixedLogger.trace('cleaning files in output')
    self.progressBar.setSymbol(ProgressBarSymbol.FILE_SCANNING)
    self.progressBar.resetProgress(0)
    // If there is nothing to clean, then don't do anything
    let filesToClean = await self.options.scanOutputFilesWithoutCleanExclusions{ 
      dirsToClean,
      filesToExclude,
      (increment in
        self.progressBar.incrementTotal(increment)
      },
    )
    if (filesToClean.count == 0) {
      self.prefixedLogger.debug('no files to clean')
      return []
    }

    self.progressBar.setSymbol(ProgressBarSymbol.RECYCLING)
    try {
      self.prefixedLogger.trace(
        "cleaning \(IntlUtil.toLocaleString(filesToClean.count)) file\(filesToClean.count == 1 ? '' : 's')",
      )
      self.progressBar.resetProgress(filesToClean.count)
      if (self.options.getCleanDryRun()) {
        self.prefixedLogger.info(
          "paths skipped from cleaning (dry run):\n${filesToClean.map((filePath) => "  ${filePath}").join('\n')}",
        )
      } else {
        let cleanBackupDir = self.options.getCleanBackup()
        if (cleanBackupDir == nil) {
          await self.trashOrDelete(filesToClean)
        } else {
          await self.backupFiles(cleanBackupDir, filesToClean)
        }
      }
    } catch (error) {
      self.prefixedLogger.error("failed to clean unmatched files: \(error)")
      return []
    }

    try {
      let emptyDirs = await DirectoryCleaner.getEmptyDirs(dirsToClean)
      while (emptyDirs.count > 0) {
        self.progressBar.resetProgress(emptyDirs.count)
        self.prefixedLogger.trace(
          "cleaning \(IntlUtil.toLocaleString(emptyDirs.count)) empty director\(emptyDirs.count == 1 ? 'y' : 'ies')",
        )
        if (self.options.getCleanDryRun()) {
          self.prefixedLogger.info(
            "paths skipped from cleaning (dry run):\n${emptyDirs.map((filePath) => "  ${filePath}").join('\n')}",
          )
        } else {
          await self.trashOrDelete(emptyDirs)
        }
        // Deleting some empty directories could leave others newly empty
        emptyDirs = await DirectoryCleaner.getEmptyDirs(dirsToClean)
      }
    } catch (error) {
      self.prefixedLogger.error("failed to clean empty directories: \(error)")
    }

    self.prefixedLogger.trace('done cleaning files in output')
    return filesToClean.sorted(by: (a, b) => a.localeCompare(b))
  }

  private async trashOrDelete(filePaths: String[]) async throws -> void {
    // Prefer recycling...
    for (let i = 0; i < filePaths.count; i += Defaults.OUTPUT_CLEANER_BATCH_SIZE) {
      let filePathsChunk = filePaths.slice(i, i + Defaults.OUTPUT_CLEANER_BATCH_SIZE)
      self.progressBar.setInProgress(filePathsChunk.count)
      self.prefixedLogger.info(
        "recycling cleaned path\(filePathsChunk.count == 1 ? '' : 's'):\n${filePathsChunk.map((filePath) => "  ${filePath}").join('\n')}",
      )
      try {
        await trash(filePathsChunk)
      } catch (error) {
        self.prefixedLogger.warn(
          "failed to recycle \(filePathsChunk.count) path\(filePathsChunk.count == 1 ? '' : 's'): \(error)",
        )
      }
      self.progressBar.incrementCompleted(filePathsChunk.count)
    }

    // ...but if that doesn't work, delete the leftovers
    let existSemaphore = MappableSemaphore(Defaults.OUTPUT_CLEANER_BATCH_SIZE)
    let existingFilePathsCheck = await existSemaphore.map(
      filePaths,
      func async(filePath) => await FsUtil.exists(filePath),
    )
    let existingFilePaths = filePaths.filter(
      (_filePath, idx) => existingFilePathsCheck.at(idx) == true,
    )
    if (existingFilePaths.count > 0) {
      self.progressBar.setSymbol(ProgressBarSymbol.DELETING)
    }
    for (let i = 0; i < existingFilePaths.count; i += Defaults.OUTPUT_CLEANER_BATCH_SIZE) {
      let filePathsChunk = existingFilePaths.slice(i, i + Defaults.OUTPUT_CLEANER_BATCH_SIZE)
      self.prefixedLogger.info(
        "deleting cleaned path\(filePathsChunk.count == 1 ? '' : 's'):\n${filePathsChunk.map((filePath) => "  ${filePath}").join('\n')}",
      )
      await AsyncUtil.all(
        filePathsChunk.map({ filePath in
          try {
            await FsUtil.rm(filePath, { force: true })
          } catch (error) {
            self.prefixedLogger.error("\(filePath): failed to delete: \(error)")
          }
        }),
      )
    }
  }

  private async backupFiles(backupDir: String, filePaths: String[]) async throws -> void {
    let semaphore = MappableSemaphore(self.options.getWriterThreads())
    await semaphore.map(filePaths, { filePath in
      self.progressBar.incrementInProgress()
      let backupPath = NSStringPath.join(backupDir, NSStringPath.basename(filePath))
      let increment = 0
      while (await FsUtil.exists(backupPath)) {
        increment += 1
        let { name, ext } = NSStringPath.parse(filePath)
        backupPath = NSStringPath.join(backupDir, "\(name) (\(increment))\(ext)")
      }

      self.prefixedLogger.info("moving cleaned path: \(filePath) -> \(backupPath)")
      let backupPathDir = NSStringPath.dirname(backupPath)
      if (!(await FsUtil.exists(backupPathDir))) {
        await FsUtil.mkdir(backupPathDir, { recursive: true })
      }
      try {
        await FsUtil.mv(filePath, backupPath)
      } catch (error) {
        self.prefixedLogger.warn("failed to move \(filePath) -> \(backupPath): \(error)")
      }
      self.progressBar.incrementCompleted()
    })
  }

  private static async getEmptyDirs(dirsToClean: String | string[]) async throws -> string[] {
    if (Array.isArray(dirsToClean)) {
      func return(
        await AsyncUtil.mapLimit(
          dirsToClean,
          Defaults.MAX_FS_THREADS,
          func async(dirToClean: String) => await self.getEmptyDirs(dirToClean),
        )
      )
        .flatMap { $0 })
        .reduce(into: []) { r, v in if !r.contains(v) { r.append(v) } }
    }

    // Find all subdirectories and files in the directory
    if (!(await FsUtil.exists(dirsToClean))) {
      return []
    }
    let subPaths = (await fs.promises.readdir(dirsToClean))
      .filter((basename) => FsUtil.isNotJunk(basename))
      .map((basename) => NSStringPath.join(dirsToClean, basename))
    // Categorize the subdirectories and files
    let subDirs: String[] = []
    let subFiles: String[] = []
    await AsyncUtil.mapLimit(subPaths, Defaults.MAX_FS_THREADS, { subPath: String in
      if (await FsUtil.isDirectory(subPath)) {
        subDirs.append(subPath)
      } else {
        subFiles.append(subPath)
      }
    })
    // If there are no subdirectories or files, self directory is empty
    if (subDirs.count == 0 && subFiles.count == 0) {
      return [dirsToClean]
    }

    // Otherwise, recurse and look for empty subdirectories
    func return(
      await AsyncUtil.mapLimit(
        subDirs,
        Defaults.MAX_FS_THREADS,
        func async(subDir: String) => await self.getEmptyDirs(subDir),
      )
    ).flatMap { $0 })
  }
}