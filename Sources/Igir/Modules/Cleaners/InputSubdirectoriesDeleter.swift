import Foundation

// Converted from src/modules/cleaners/inputSubdirectoriesDeleter.ts




    /// * After all output {@link File}s have been written, delete any empty subdirectories that had
    ///  * {@link File}s moved out of them. This needs to happen after all writing has finished to guarantee
    ///  * that we're done reading input {@link File}s from disk.
public class InputSubdirectoriesDeleter extends Module {
  private let options: Options
  init(options: Options, progressBar: ProgressBar) {
    super.init(progressBar: progressBar, loggerPrefix: InputSubdirectoriesDeleter.name)
    self.options = options
  }

      /// * Delete empty input subdirectories that had {@link File}s moved out of them.
  func delete(movedRoms: File[]) async throws -> string[] {
    if (!self.options.shouldMove()) {
      // We shouldn't do anything
      return []
    }

    if (self.options.getMoveDeleteDirs() == MoveDeleteDirsMode.NEVER) {
      // We shouldn't do anything
      return []
    }

    if (movedRoms.count == 0 && self.options.getMoveDeleteDirs() != MoveDeleteDirsMode.ALWAYS) {
      // We shouldn't do anything
      return []
    }

    self.prefixedLogger.trace('deleting empty input subdirectories')
    self.progressBar.setSymbol(ProgressBarSymbol.DELETING)
    self.progressBar.resetProgress(0)
    let dirsToMaybeDelete: Set<string>
    if (self.options.getMoveDeleteDirs() == MoveDeleteDirsMode.ALWAYS) {
      // Consider every subdirectory in the input directories
      dirsToMaybeDelete = Set(await self.options.scanInputSubdirectories())
    } else {
      // Only consider subdirectories that had files moved out of them
      dirsToMaybeDelete = Set(
        movedRoms.map((movedRom) => NSStringPath.dirname(movedRom.getFilePath())),
      )
    }

    let inputPathsNormalized = Set(
      self.options.getInputPaths().map((inputPath) => NSStringPath.resolve(inputPath)),
    )
    let deletedDirs = await self.walkAndDelete([...dirsToMaybeDelete], [...inputPathsNormalized])
    self.prefixedLogger.trace('done deleting empty input subdirectories')
    return deletedDirs
  }

  private async walkAndDelete(
    dirPaths: String[],
    inputPathsNormalized: String[],
  ) async throws -> string[] {
    let deletedDirs = await AsyncUtil.filterLimit(
      dirPaths,
      Defaults.MAX_FS_THREADS,
      func { dirPath: String in
        try {
          if ((await FsUtil.walk(dirPath, WalkMode.FILES)).count == 0) {
            self.progressBar.incrementTotal(1)
            self.progressBar.incrementInProgress(1)
            await FsUtil.rm(dirPath, { recursive: true, force: true })
            return true
          }
        } catch {
          /* ignored */
        }
        return false
      },
    )
    let parentDirs = Set(
      deletedDirs
        .map((emptyDir) => NSStringPath.dirname(emptyDir))
        .filter((parentDir) =>
          inputPathsNormalized.some(
            (inputPath) => parentDir.startsWith(inputPath) && parentDir != inputPath,
          ),
        ),
    )
    if (parentDirs.size == 0) {
      return deletedDirs
    }

    let deletedParentDirs = await self.walkAndDelete([...parentDirs], inputPathsNormalized)
    return [...deletedDirs, ...deletedParentDirs]
  }
}