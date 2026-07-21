import Foundation

/// Scan for patches and parse them into the correct supported type.
public class PatchScanner: Scanner {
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
            loggerPrefix: "PatchScanner"
        )
    }

    public func scan() async throws -> [Patch] {
        prefixedLogger.trace("scanning patch files")
        progressBar.setSymbol(ProgressBarSymbol.fileScanning)
        progressBar.resetProgress(0)

        let patchFilePaths = try await options.scanPatchFilesWithoutExclusions { increment in
            self.progressBar.incrementTotal(increment)
        }
        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(patchFilePaths.count)) patch file\(patchFilePaths.count == 1 ? "" : "s")"
        )
        progressBar.resetProgress(patchFilePaths.count)

        let patchFiles = try await getUniqueFilesFromPaths(patchFilePaths, checksumBitmask: .crc32)
        progressBar.resetProgress(patchFiles.count)

        let patches = try await parsePatchFiles(patchFiles)
        for patch in patches where patch.getCrcBefore() == "00000000" {
            prefixedLogger.warn("\(patch): couldn't parse base file CRC")
        }

        prefixedLogger.trace("done scanning patch files")
        return patches
    }

    private func parsePatchFiles(_ patchFiles: [File]) async throws -> [Patch] {
        prefixedLogger.trace(
            "parsing \(IntlUtil.toLocaleString(patchFiles.count)) patch file\(patchFiles.count == 1 ? "" : "s")"
        )
        guard !patchFiles.isEmpty else { return [] }

        progressBar.setName("Parsing patches")
        progressBar.setSymbol(ProgressBarSymbol.patchParsing)

        var patches: [Patch] = []
        for patchFile in patchFiles {
            progressBar.incrementInProgress(1)
            let childBar = progressBar.addChildBar(options: SingleBarOptions(
                name: patchFile.toString(),
                total: patchFile.getSize(),
                progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
            ))
            do {
                if let patch = try await patchFromFile(patchFile) {
                    patches.append(patch)
                }
            } catch {
                prefixedLogger.warn("\(patchFile.toString()): failed to parse patch: \(error)")
            }
            childBar.delete()
            progressBar.incrementCompleted(1)
        }
        return patches
    }

    private func patchFromFile(_ file: File) async throws -> Patch? {
        if let patch = try await PatchFactory.patchFromFilename(file) {
            prefixedLogger.trace("\(patch): found \(type(of: patch)) from patch filename extension")
            return patch
        }
        if let patch = try await PatchFactory.patchFromFileContents(file) {
            prefixedLogger.trace("\(patch): found \(type(of: patch)) from patch file contents")
            return patch
        }
        prefixedLogger.trace("\(file.toString()): is not a known patch file")
        return nil
    }
}
