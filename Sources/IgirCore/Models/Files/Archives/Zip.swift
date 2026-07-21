import Foundation
import IgirTorrentZip

public final class Zip: ArchiveBase, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".zip", ".zip64", ".apk", ".ipa", ".jar", ".pk3"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }

    /// Write a ZIP at this archive's path containing the given input/output entry pairs.
    public func createArchive(
        _ inputToOutput: [(File, ArchiveEntry<Zip>)],
        zipFormat: ZipFormat,
        compressorThreads: Int,
        callback: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws {
        let tempZipFile = try await FsUtil.mktemp(prefix: getFilePath())
        let format: TorrentZipFormat = zipFormat == .rvzstd ? .rvzstd : .torrentZip
        let torrentZip = try TZWriter.open(filePath: tempZipFile, format: format)

        do {
            try await Self.addArchiveEntries(
                torrentZip: torrentZip,
                inputToOutput: inputToOutput,
                compressorThreads: compressorThreads,
                callback: callback
            )
            try torrentZip.finalize()
            _ = try await FsUtil.mv(oldPath: tempZipFile, newPath: getFilePath())
        } catch {
            try? torrentZip.close()
            try? await FsUtil.rm(tempZipFile, force: true)
            throw error
        }
        try? await FsUtil.rm(tempZipFile, force: true)
    }

    private static func addArchiveEntries(
        torrentZip: TZWriter,
        inputToOutput: [(File, ArchiveEntry<Zip>)],
        compressorThreads: Int,
        callback: (@Sendable (Int, Int) -> Void)?
    ) async throws {
        let keptPaths = Set(
            TorrentZipPath.sortedTorrentZipOrder(inputToOutput.map { $0.1.getEntryPath() })
        )
        let inputToOutputSorted = inputToOutput
            .filter { keptPaths.contains(TorrentZipPath.normalize($0.1.getEntryPath())) }
            .sorted { TorrentZipPath.lessThan($0.1.getEntryPath(), $1.1.getEntryPath()) }

        var sizeWritten = 0
        let sizeTotal = inputToOutputSorted.reduce(0) { $0 + $1.1.getSize() }

        for (inputFile, outputArchiveEntry) in inputToOutputSorted {
            let data = try await readInputFileData(inputFile)
            var lastProgress = 0
            try torrentZip.addStream(
                data: data,
                filename: TorrentZipPath.normalize(outputArchiveEntry.getEntryPath()),
                uncompressedSize: UInt64(inputFile.getSize()),
                compressorThreads: compressorThreads,
                progressCallback: { progress in
                    lastProgress = progress
                    callback?(sizeWritten + progress, sizeTotal)
                }
            )
            sizeWritten += lastProgress
        }
    }

    private static func readInputFileData(_ file: File) async throws -> Data {
        try await file.extractToTempFile { tempPath in
            try Data(contentsOf: URL(fileURLWithPath: tempPath))
        }
    }
}
