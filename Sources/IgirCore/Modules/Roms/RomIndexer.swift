import Foundation

/// Indexes files by checksum and sorts duplicate files by a set of preferences.
public final class RomIndexer: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: RomIndexer.self))
    }

    /// Index files.
    public func index(_ files: [File]) -> IndexedFiles {
        prefixedLogger.trace(
            "indexing \(IntlUtil.toLocaleString(files.count)) file\(files.count == 1 ? "" : "s")"
        )
        progressBar.setSymbol(ProgressBarSymbol.romIndexing)
        progressBar.resetProgress(files.count)

        let result = IndexedFiles.fromFiles(files)
        result.sortFiles { fileOne, fileTwo in
            compare(fileOne, fileTwo) < 0
        }
        progressBar.incrementCompleted(files.count)

        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(result.getSize())) unique file\(result.getSize() == 1 ? "" : "s")"
        )
        prefixedLogger.trace("done indexing files")
        return result
    }

    private func compare(_ fileOne: File, _ fileTwo: File) -> Int {
        let outputDir = options.getOutputDirRoot()

        // First, prefer files that aren't from the output directory
        let fileOneIsOutputFile = fileOne.getCanBeCandidateInput() ? 0 : 1
        let fileTwoIsOutputFile = fileTwo.getCanBeCandidateInput() ? 0 : 1
        if fileOneIsOutputFile != fileTwoIsOutputFile {
            return fileOneIsOutputFile - fileTwoIsOutputFile
        }

        // Prefer either archives or un-archived/plain files
        let preferArchive = options.getPreferFiletype() == .archive
        let fileOneArchive = (fileOne is any ArchiveEntryProtocol) == preferArchive ? 0 : 1
        let fileTwoArchive = (fileTwo is any ArchiveEntryProtocol) == preferArchive ? 0 : 1
        if fileOneArchive != fileTwoArchive {
            return fileOneArchive - fileTwoArchive
        }

        // Then, prefer files whose filename matches the preferred regex
        if let preferFilenameRegex = options.getPreferFilenameRegex() {
            let fileOneMatches = preferFilenameRegex.contains {
                Game.matches($0, in: fileOne.getFilePath())
            } ? 0 : 1
            let fileTwoMatches = preferFilenameRegex.contains {
                Game.matches($0, in: fileTwo.getFilePath())
            } ? 0 : 1
            if fileOneMatches != fileTwoMatches {
                return fileOneMatches - fileTwoMatches
            }
        }

        // Prefer files of the preferred archive type
        let fileOneArchived = Self.archiveEntryPriority(fileOne)
        let fileTwoArchived = Self.archiveEntryPriority(fileTwo)
        if fileOneArchived != fileTwoArchived {
            return fileOneArchived - fileTwoArchived
        }

        // Then, prefer files that are NOT already in the output directory
        if options.getOverwrite() || options.getOverwriteInvalid() {
            let fileOneInOutput = fileOne.getFilePath().hasPrefix(outputDir) ? 1 : 0
            let fileTwoInOutput = fileTwo.getFilePath().hasPrefix(outputDir) ? 1 : 0
            if fileOneInOutput != fileTwoInOutput {
                return fileOneInOutput - fileTwoInOutput
            }
        }

        // Otherwise, be deterministic
        return fileOne.toString().localizedCompare(fileTwo.toString()).rawValue
    }

    /// Ordering should match FileFactory archive-from-extension priority.
    private static func archiveEntryPriority(_ file: File) -> Int {
        guard let entry = file as? any ArchiveEntryProtocol else { return 0 }
        let archive = entry.getArchive()
        if archive is Zip { return 1 }
        if archive is Tar { return 2 }
        if archive is Rar { return 3 }
        if archive is SevenZip { return 4 }
        if archive is Maxcso { return 5 }
        if archive is Dolphin { return 6 }
        if archive is Chd { return 7 }
        return 99
    }
}
