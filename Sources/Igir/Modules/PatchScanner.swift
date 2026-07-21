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
        await progressBar.setSymbol(ProgressBarSymbol.fileScanning)
        await progressBar.resetProgress(0)

        let patchFilePaths = try await options.scanPatchFilesWithoutExclusions { increment in
            await progressBar.incrementTotal(increment)
        }
        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(patchFilePaths.count)) patch file\(patchFilePaths.count == 1 ? "" : "s")"
        )
        await progressBar.resetProgress(patchFilePaths.count)

        let patchFiles = try await getUniqueFilesFromPaths(patchFilePaths, checksumBitmask: .crc32)
        await progressBar.resetProgress(patchFiles.count)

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

        await progressBar.setName("Parsing patches")
        await progressBar.setSymbol(ProgressBarSymbol.patchParsing)

        var patches: [Patch] = []
        for patchFile in patchFiles {
            await progressBar.incrementInProgress()
            let childBar = await progressBar.addChildBar(
                name: patchFile.description,
                total: patchFile.getSize(),
                progressFormatter: FsUtil.sizeReadable
            )
            do {
                if let patch = try await patchFromFile(patchFile) {
                    patches.append(patch)
                }
            } catch {
                prefixedLogger.warn("\(patchFile): failed to parse patch: \(error)")
            }
            await childBar.delete()
            await progressBar.incrementCompleted()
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
        prefixedLogger.trace("\(file): is not a known patch file")
        return nil
    }
}
