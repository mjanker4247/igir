import Foundation

/// Scan the input directory for ROM files.
public class RomScanner: Scanner {
    public init(
        options: Options,
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        mappableSemaphore: MappableSemaphore
    ) {
        super.init(
            options: options,
            progressBar: progressBar,
            fileFactory: fileFactory,
            mappableSemaphore: mappableSemaphore,
            loggerPrefix: "RomScanner"
        )
    }

    public func scan(
        checksumBitmask: Int = ChecksumBitmask.crc32.rawValue,
        shouldChecksumArchives: Bool = false
    ) async throws -> [File] {
        prefixedLogger.trace("scanning ROM files")
        progressBar.setSymbol(ProgressBarSymbol.fileScanning)
        progressBar.resetProgress(0)

        var filePathsToProcess = try await options.scanInputFilesWithoutExclusions { increment in
            self.progressBar.incrementTotal(increment)
        }
        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(filePathsToProcess.count)) input file\(filePathsToProcess.count == 1 ? "" : "s")"
        )

        var outputFilePathsSet = Set<String>()
        if options.shouldPlaylist() || options.shouldClean() || options.shouldReport() {
            let inputSet = Set(filePathsToProcess)
            let outputFilePaths = try await options.scanOutputFilesWithoutCleanExclusions(
                outputDirs: [options.getOutputDirRoot()],
                writtenFiles: []
            ) { increment in
                self.progressBar.incrementTotal(increment)
            }

            prefixedLogger.trace(
                "found \(IntlUtil.toLocaleString(outputFilePaths.count)) output file\(outputFilePaths.count == 1 ? "" : "s")"
            )
            for filePath in outputFilePaths where !inputSet.contains(filePath) {
                filePathsToProcess.append(filePath)
                outputFilePathsSet.insert(filePath)
            }
        }

        progressBar.setSymbol(ProgressBarSymbol.romHashing)
        progressBar.resetProgress(filePathsToProcess.count)

        var files = try await getFilesFromPaths(
            filePathsToProcess,
            checksumBitmask: checksumBitmask,
            shouldChecksumArchives: shouldChecksumArchives
        )

        if !outputFilePathsSet.isEmpty {
            files = files.map { file in
                outputFilePathsSet.contains(file.getFilePath())
                    ? file.withProps(FileProps(
                        filePath: file.getFilePath(),
                        size: file.getSize(),
                        checksumBitmask: file.checksumBitmask,
                        crc32: file.getCrc32(),
                        crc32WithoutHeader: file.getCrc32WithoutHeader(),
                        md5: file.getMd5(),
                        md5WithoutHeader: file.getMd5WithoutHeader(),
                        sha1: file.getSha1(),
                        sha1WithoutHeader: file.getSha1WithoutHeader(),
                        sha256: file.getSha256(),
                        sha256WithoutHeader: file.getSha256WithoutHeader(),
                        symlinkSource: file.getSymlinkSource(),
                        fileHeader: file.getFileHeader(),
                        paddings: file.getPaddings(),
                        patch: file.getPatch(),
                        canBeCandidateInput: false
                    ))
                    : file
            }
        }

        prefixedLogger.trace("done scanning ROM files")
        return files
    }
}
