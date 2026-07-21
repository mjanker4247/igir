import Foundation

/// Base class for every input file scanner.
public class Scanner: Module {
    public let options: Options
    public let mappableSemaphore: MappableSemaphore
    private let fileFactory: FileFactory

    public init(
        options: Options,
        progressBar: ProgressBar,
        fileFactory: FileFactory,
        mappableSemaphore: MappableSemaphore,
        loggerPrefix: String
    ) {
        self.options = options
        self.mappableSemaphore = mappableSemaphore
        self.fileFactory = fileFactory
        super.init(progressBar: progressBar, loggerPrefix: loggerPrefix)
    }

    public func getFilesFromPaths(
        _ filePaths: [String],
        checksumBitmask: Int,
        shouldChecksumArchives: Bool = false
    ) async throws -> [File] {
        let nested = try await mappableSemaphore.map(filePaths) { inputFile in
            await self.progressBar.incrementInProgress()
            let childBar = await self.progressBar.addChildBar(
                name: inputFile,
                total: try await FsUtil.size(inputFile),
                progressFormatter: FsUtil.sizeReadable
            )

            var files: [File]
            do {
                files = try await self.getFilesFromPath(
                    inputFile,
                    checksumBitmask: checksumBitmask,
                    shouldChecksumArchives: shouldChecksumArchives,
                    progressBar: childBar
                )
            } catch {
                await childBar.delete()
                throw error
            }
            await childBar.delete()

            if checksumBitmask != 0 {
                files = files.map { file in
                    file.withProps(
                        crc32: Self.isValidHex(file.getCrc32(), length: 8) ? file.getCrc32() : nil,
                        crc32WithoutHeader: Self.isValidHex(file.getCrc32WithoutHeader(), length: 8)
                            ? file.getCrc32WithoutHeader() : nil,
                        md5: Self.isValidHex(file.getMd5(), length: 32) ? file.getMd5() : nil,
                        md5WithoutHeader: Self.isValidHex(file.getMd5WithoutHeader(), length: 32)
                            ? file.getMd5WithoutHeader() : nil,
                        sha1: Self.isValidHex(file.getSha1(), length: 40) ? file.getSha1() : nil,
                        sha1WithoutHeader: Self.isValidHex(file.getSha1WithoutHeader(), length: 40)
                            ? file.getSha1WithoutHeader() : nil,
                        sha256: Self.isValidHex(file.getSha256(), length: 64) ? file.getSha256() : nil,
                        sha256WithoutHeader: Self.isValidHex(file.getSha256WithoutHeader(), length: 64)
                            ? file.getSha256WithoutHeader() : nil
                    )
                }

                files = files.map { file in
                    if file is ArchiveEntry && self.options.getInputChecksumQuick() {
                        return file
                    }
                    return file.withProps(
                        crc32: (checksumBitmask & ChecksumBitmask.crc32.rawValue) != 0 ? file.getCrc32() : nil,
                        crc32WithoutHeader: (checksumBitmask & ChecksumBitmask.crc32.rawValue) != 0
                            ? file.getCrc32WithoutHeader() : nil,
                        md5: (checksumBitmask & ChecksumBitmask.md5.rawValue) != 0 ? file.getMd5() : nil,
                        md5WithoutHeader: (checksumBitmask & ChecksumBitmask.md5.rawValue) != 0
                            ? file.getMd5WithoutHeader() : nil,
                        sha1: (checksumBitmask & ChecksumBitmask.sha1.rawValue) != 0 ? file.getSha1() : nil,
                        sha1WithoutHeader: (checksumBitmask & ChecksumBitmask.sha1.rawValue) != 0
                            ? file.getSha1WithoutHeader() : nil,
                        sha256: (checksumBitmask & ChecksumBitmask.sha256.rawValue) != 0 ? file.getSha256() : nil,
                        sha256WithoutHeader: (checksumBitmask & ChecksumBitmask.sha256.rawValue) != 0
                            ? file.getSha256WithoutHeader() : nil,
                        checksumBitmask: checksumBitmask
                    )
                }
            }

            logWarnings(files)
            await self.progressBar.incrementCompleted()
            return files
        }
        return nested.flatMap { $0 }
    }

    public func getUniqueFilesFromPaths(
        _ filePaths: [String],
        checksumBitmask: ChecksumBitmask
    ) async throws -> [File] {
        guard checksumBitmask != .none else {
            throw IgirException("must provide ChecksumBitmask when getting unique files")
        }
        let foundFiles = try await getFilesFromPaths(filePaths, checksumBitmask: checksumBitmask.rawValue)
        var seen = Set<String>()
        return foundFiles.filter { file in
            let code = file.hashCode()
            guard !seen.contains(code) else { return false }
            seen.insert(code)
            return true
        }
    }

    private func getFilesFromPath(
        _ filePath: String,
        checksumBitmask: Int,
        shouldChecksumArchives: Bool,
        progressBar: ProgressBar
    ) async throws -> [File] {
        do {
            if await FsUtil.isSymlink(filePath) {
                let realFilePath = try await FsUtil.readlinkResolved(filePath)
                if !(await FsUtil.exists(realFilePath)) {
                    prefixedLogger.warn("\(filePath): broken symlink, '\(realFilePath)' doesn't exist")
                    return []
                }
            }

            let entryBitmask = options.getInputChecksumQuick()
                ? ChecksumBitmask.none.rawValue : checksumBitmask

            var filesFromPath = try await fileFactory.filesFrom(
                filePath,
                fileChecksumBitmask: checksumBitmask,
                entryChecksumBitmask: entryBitmask
            ) { progress, total in
                await progressBar.setCompleted(progress)
                if let total {
                    await progressBar.setTotal(total)
                }
            }

            for fileFromPath in filesFromPath {
                if let entry = fileFromPath as? ArchiveEntry,
                   FileFactory.isExtensionArchive(entry.getExtractedFilePath()) {
                    prefixedLogger.warn(
                        "\(filePath): can't scan archives within archives: \(entry.getExtractedFilePath())"
                    )
                }
            }

            let isFileAnArchive = filesFromPath.contains { $0 is ArchiveEntry }
            if shouldChecksumArchives && isFileAnArchive {
                let archiveFile = try await fileFactory.fileFrom(filePath, checksumBitmask: checksumBitmask) { progress, _ in
                    await progressBar.setCompleted(progress)
                }
                filesFromPath.append(archiveFile)
            }

            if filesFromPath.isEmpty {
                if options.getInputChecksumQuick() {
                    prefixedLogger.warn(
                        "\(filePath): didn't find any files in the archive, try disabling --input-checksum-quick"
                    )
                } else {
                    prefixedLogger.warn("\(filePath): didn't find any files in the archive")
                }
            }

            return filesFromPath.filter { fileFromPath in
                JunkFilter.isNotJunk(fileFromPath.getFilePath())
                    && (!(fileFromPath is ArchiveEntry)
                        || JunkFilter.isNotJunk((fileFromPath as! ArchiveEntry).getExtractedFilePath()))
            }
        } catch {
            prefixedLogger.error("\(filePath): failed to parse file: \(error)")
            return []
        }
    }

    private func logWarnings(_ files: [File]) {
        guard options.getInputChecksumQuick() else { return }

        let archiveWithoutChecksums = files
            .compactMap { $0 as? ArchiveEntry }
            .map { $0.getArchive() }
            .first { $0 is Gzip || $0 is Tar }

        if let archive = archiveWithoutChecksums {
            prefixedLogger.warn(
                "\(archive.getFilePath()): quick checksums will skip \(archive.getExtension()) files"
            )
        }
    }

    private static func isValidHex(_ value: String?, length: Int) -> Bool {
        guard let value else { return false }
        let pattern = "^[0-9a-f]{\(length)}$"
        return value.range(of: pattern, options: .regularExpression) != nil
    }
}

/// Minimal junk-file filter (mirrors the "junk" npm package).
public enum JunkFilter {
    public static func isNotJunk(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent
        if name.hasPrefix(".") { return false }
        let junk = ["Thumbs.db", "desktop.ini", ".DS_Store"]
        return !junk.contains(name)
    }
}
