import Foundation
import IgirTorrentZip
import IgirZip

public final class Zip: ArchiveBase, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".zip", ".zip64", ".apk", ".ipa", ".jar", ".pk3"] }
    public override func getExtension() -> String { Self.getExtensions()[0] }
    public override func canExtract(_ archiveEntry: any ArchiveEntryProtocol) -> Bool { true }
    public override func hasMeaningfulEntryPaths() -> Bool { true }

    private lazy var zipReader = ZipReader(zipFilePath: getFilePath())

    public override func getArchiveEntries(
        checksumBitmask: ChecksumBitmask,
        callback: FsReadCallback? = nil,
        shouldForceChecksumCalculation: Bool = false
    ) async throws -> [any ArchiveEntryProtocol] {
        let headers = try zipReader.centralDirectoryFileHeaders()
        let totalBytes = headers.reduce(0) { $0 + Int($1.uncompressedSizeResolved()) }
        callback?(0, totalBytes)

        let fileHeaders = headers.filter { !$0.isDirectory() }
        let needsComputedChecksums =
            !checksumBitmask.subtracting(.crc32).isEmpty
            || (shouldForceChecksumCalculation && checksumBitmask.contains(.crc32))

        let progressBox = ProgressBox()
        let concurrency = max(1, Defaults.archiveEntryScannerThreadsPerArchive)

        return try await withThrowingTaskGroup(of: (Int, ArchiveEntry<Zip>).self) { group in
            var nextIndex = 0
            var inFlight = 0
            var results = Array<ArchiveEntry<Zip>?>(repeating: nil, count: fileHeaders.count)

            func enqueue(_ index: Int) {
                let header = fileHeaders[index]
                inFlight += 1
                group.addTask {
                    let entry = try await self.makeArchiveEntry(
                        header: header,
                        checksumBitmask: checksumBitmask,
                        needsComputedChecksums: needsComputedChecksums,
                        progressBox: progressBox,
                        callback: callback
                    )
                    return (index, entry)
                }
            }

            while nextIndex < fileHeaders.count && inFlight < concurrency {
                enqueue(nextIndex)
                nextIndex += 1
            }

            for try await (index, entry) in group {
                results[index] = entry
                inFlight -= 1
                if nextIndex < fileHeaders.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }

            return results.compactMap { $0 }
        }
    }

    public override func extractEntryToFile(
        entryPath: String,
        extractedFilePath: String,
        callback: FsReadCallback? = nil
    ) async throws {
        let extractedDir = (extractedFilePath as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(extractedDir)) {
            try await FsUtil.mkdir(extractedDir, recursive: true)
        }

        let normalizedEntryPath = entryPath.replacingOccurrences(of: "\\", with: "/")
        let headers = try zipReader.centralDirectoryFileHeaders()
        guard let header = headers.first(where: {
            $0.fileNameResolved().replacingOccurrences(of: "\\", with: "/") == normalizedEntryPath
        }) else {
            throw IgirException("didn't find entry '\(entryPath)'")
        }

        if header.isEncrypted() {
            throw IgirException("failed to read '\(getFilePath())|\(entryPath)': entry is encrypted")
        }

        let data: Data
        do {
            data = try header.readUncompressedData()
        } catch {
            throw IgirException("failed to read '\(getFilePath())|\(entryPath)': \(error)")
        }

        try writeExtractedData(data, to: extractedFilePath, callback: callback)
    }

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

    private func makeArchiveEntry(
        header: CentralDirectoryFileHeader,
        checksumBitmask: ChecksumBitmask,
        needsComputedChecksums: Bool,
        progressBox: ProgressBox,
        callback: FsReadCallback?
    ) async throws -> ArchiveEntry<Zip> {
        if header.isEncrypted() {
            throw IgirException(
                "failed to read '\(getFilePath())|\(header.fileNameResolved())': entry is encrypted"
            )
        }

        let headerCrc32 = header.uncompressedCrc32String()
        var crc32 = headerCrc32
        var md5: String?
        var sha1: String?
        var sha256: String?

        if needsComputedChecksums {
            let data = try header.readUncompressedData()
            let checksums = try await FileChecksums.hashData(data, checksumBitmask: checksumBitmask)
            let entrySize = Int(header.uncompressedSizeResolved())
            progressBox.add(entrySize)
            callback?(progressBox.value, nil)

            if let computedCrc = checksums.crc32, computedCrc != headerCrc32 {
                logger.warn(
                    "\(getFilePath()): zip is invalid, the central directory file header for '\(header.fileNameResolved())' has the CRC32 \(headerCrc32) but it should be \(computedCrc)"
                )
                crc32 = computedCrc
            } else if let computedCrc = checksums.crc32 {
                crc32 = computedCrc
            }
            md5 = checksums.md5
            sha1 = checksums.sha1
            sha256 = checksums.sha256
        }

        return try await ArchiveEntry.entryOf(
            ArchiveEntryProps(
                archive: self,
                entryPath: header.fileNameResolved(),
                size: Int(header.uncompressedSizeResolved()),
                crc32: crc32,
                md5: md5,
                sha1: sha1,
                sha256: sha256
            ),
            checksumBitmask: checksumBitmask
        )
    }

    private func writeExtractedData(
        _ data: Data,
        to extractedFilePath: String,
        callback: FsReadCallback?
    ) throws {
        guard let callback else {
            try FsUtil.writeFile(extractedFilePath, data: data)
            return
        }

        let total = data.count
        FileManager.default.createFile(atPath: extractedFilePath, contents: nil)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: extractedFilePath))
        defer { try? handle.close() }

        let chunkSize = Defaults.fileReadingChunkSize
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            try handle.write(contentsOf: data.subdata(in: offset..<end))
            offset = end
            callback(offset, total)
        }
        if total == 0 {
            callback(0, 0)
        }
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

/// Thread-safe progress accumulator for concurrent archive entry hashing.
private final class ProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return _value
    }

    func add(_ delta: Int) {
        lock.lock()
        defer { lock.unlock() }
        _value += delta
    }
}
