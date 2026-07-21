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
            self.progressBar.incrementInProgress(1)
            let childBar = self.progressBar.addChildBar(options: SingleBarOptions(
                name: inputFile,
                total: Int(await FsUtil.size(inputFile)),
                progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
            ))

            var files: [File]
            do {
                files = try await self.getFilesFromPath(
                    inputFile,
                    checksumBitmask: checksumBitmask,
                    shouldChecksumArchives: shouldChecksumArchives,
                    progressBar: childBar
                )
            } catch {
                childBar.delete()
                throw error
            }
            childBar.delete()

            if checksumBitmask != 0 {
                files = files.map { file in
                    file.withProps(FileProps(
                        filePath: file.getFilePath(),
                        size: file.getSize(),
                        checksumBitmask: file.checksumBitmask,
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
                            ? file.getSha256WithoutHeader() : nil,
                        symlinkSource: file.getSymlinkSource(),
                        fileHeader: file.getFileHeader(),
                        paddings: file.getPaddings(),
                        patch: file.getPatch(),
                        canBeCandidateInput: file.canBeCandidateInput
                    ))
                }

                files = files.map { file in
                    if file is any ArchiveEntryProtocol && self.options.getInputChecksumQuick() {
                        return file
                    }
                    let bitmask = ChecksumBitmask(rawValue: checksumBitmask)
                    return file.withProps(FileProps(
                        filePath: file.getFilePath(),
                        size: file.getSize(),
                        checksumBitmask: bitmask.isEmpty ? nil : bitmask,
                        crc32: bitmask.contains(.crc32) ? file.getCrc32() : nil,
                        crc32WithoutHeader: bitmask.contains(.crc32) ? file.getCrc32WithoutHeader() : nil,
                        md5: bitmask.contains(.md5) ? file.getMd5() : nil,
                        md5WithoutHeader: bitmask.contains(.md5) ? file.getMd5WithoutHeader() : nil,
                        sha1: bitmask.contains(.sha1) ? file.getSha1() : nil,
                        sha1WithoutHeader: bitmask.contains(.sha1) ? file.getSha1WithoutHeader() : nil,
                        sha256: bitmask.contains(.sha256) ? file.getSha256() : nil,
                        sha256WithoutHeader: bitmask.contains(.sha256) ? file.getSha256WithoutHeader() : nil,
                        symlinkSource: file.getSymlinkSource(),
                        fileHeader: file.getFileHeader(),
                        paddings: file.getPaddings(),
                        patch: file.getPatch(),
                        canBeCandidateInput: file.canBeCandidateInput
                    ))
                }
            }

            self.logWarnings(files)
            self.progressBar.incrementCompleted(1)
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
                let realFilePath = try await FsUtil.readlinkResolved(link: filePath)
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
                progressBar.setCompleted(progress)
                if let total {
                    progressBar.setTotal(total)
                }
            }

            for fileFromPath in filesFromPath {
                if fileFromPath is any ArchiveEntryProtocol,
                   FileFactory.isExtensionArchive(fileFromPath.getExtractedFilePath()) {
                    prefixedLogger.warn(
                        "\(filePath): can't scan archives within archives: \(fileFromPath.getExtractedFilePath())"
                    )
                }
            }

            let isFileAnArchive = filesFromPath.contains { $0 is any ArchiveEntryProtocol }
            if shouldChecksumArchives && isFileAnArchive {
                let archiveFile = try await fileFactory.fileFrom(filePath, checksumBitmask: checksumBitmask) { progress, _ in
                    progressBar.setCompleted(progress)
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
                    && (!(fileFromPath is any ArchiveEntryProtocol)
                        || JunkFilter.isNotJunk(fileFromPath.getExtractedFilePath()))
            }
        } catch {
            prefixedLogger.error("\(filePath): failed to parse file: \(error)")
            return []
        }
    }

    private func logWarnings(_ files: [File]) {
        guard options.getInputChecksumQuick() else { return }

        let archiveWithoutChecksums = files
            .compactMap { $0 as? any ArchiveEntryProtocol }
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

/// Minimal junk-file filter for desktop metadata files (.DS_Store, Thumbs.db, etc.).
public enum JunkFilter {
    public static func isNotJunk(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent
        if name.hasPrefix(".") { return false }
        let junk = ["Thumbs.db", "desktop.ini", ".DS_Store"]
        return !junk.contains(name)
    }
}
