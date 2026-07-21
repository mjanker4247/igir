import Foundation

/// If no DATs are provided, implicitly create some from input files.
public final class DatGameInferrer: Module {
    private static let defaultDatName = PackageInfo.name

    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: DatGameInferrer.self))
    }

    public func infer(romFiles: [File]) async throws -> [any DAT] {
        prefixedLogger.trace(
            "inferring DATs for \(IntlUtil.toLocaleString(romFiles.count)) ROM\(romFiles.count == 1 ? "" : "s")"
        )

        let normalizedInputPaths = options.getInputPaths().map {
            ($0.replacingOccurrences(of: #"([\\/][?*]+)+$"#, with: "", options: .regularExpression) as NSString).standardizingPath
        }

        var inputPathsToRomFiles: [String: [File]] = [:]
        for file in romFiles {
            let filePath = file.getFilePath()
            let matchedInputPaths = normalizedInputPaths.filter { filePath.hasPrefix($0) }
            let inputPathsToUse = matchedInputPaths.isEmpty ? [Self.defaultDatName] : matchedInputPaths
            for inputPath in inputPathsToUse {
                inputPathsToRomFiles[inputPath, default: []].append(file)
            }
        }

        prefixedLogger.trace(
            "inferred \(IntlUtil.toLocaleString(inputPathsToRomFiles.count)) DAT\(inputPathsToRomFiles.count == 1 ? "" : "s")"
        )

        var dats: [any DAT] = []
        for (inputPath, datRomFiles) in inputPathsToRomFiles {
            dats.append(try await createDAT(inputPath: inputPath, romFiles: datRomFiles))
        }

        prefixedLogger.trace("done inferring DATs")
        return dats
    }

    private func createDAT(inputPath: String, romFiles: [File]) async throws -> any DAT {
        var remainingRomFiles = Self.enrichLikeFiles(romFiles)
        var gameNamesToRomFiles: [(String, [File])] = []

        let inferFunctions: [( [File]) async throws -> [(String, [File])]] = [
            { self.inferArchiveEntries($0) },
            { try await self.inferBinCueFiles($0) },
            { try await self.inferGdiFiles($0) },
            { self.inferRawFiles(inputPath: inputPath, romFiles: $0) },
        ]

        for inferFunction in inferFunctions {
            let result = try await inferFunction(remainingRomFiles)
            gameNamesToRomFiles.append(contentsOf: result)

            let consumedFiles = Set(result.flatMap(\.1).map { $0.toString() })
            remainingRomFiles = remainingRomFiles.filter { !consumedFiles.contains($0.toString()) }
        }

        let games = gameNamesToRomFiles.map { gameName, gameRomFiles in
            let roms = gameRomFiles.map { romFile -> ROM in
                let props = ROMProps(
                    name: romFile.getExtractedFilePath(),
                    size: romFile.getSize(),
                    crc32: romFile.getCrc32(),
                    md5: romFile.getMd5(),
                    sha1: romFile.getSha1(),
                    sha256: romFile.getSha256()
                )
                if let entry = romFile as? ArchiveEntry<ChdRaw>, entry.getSize() == 0 {
                    return Disk(DiskProps(
                        name: props.name,
                        size: props.size,
                        crc32: props.crc32,
                        md5: props.md5,
                        sha1: props.sha1,
                        sha256: props.sha256,
                        status: props.status,
                        merge: props.merge,
                        bios: props.bios
                    ))
                }
                return ROM(props)
            }
            .uniqued(by: { $0.getName() })
            .sorted { $0.getName().localizedCompare($1.getName()) == .orderedAscending }

            return Game(GameProps(
                name: gameName,
                roms: roms.filter { !($0 is Disk) },
                disks: roms.compactMap { $0 as? Disk },
                description: gameName,
                dir2datSource: Array(Set(gameRomFiles.map { $0.getFilePath() })).sorted().joined(separator: ", ")
            ))
        }
        .uniqued(by: { $0.hashCode() })

        let datName = (inputPath as NSString).lastPathComponent
        return LogiqxDAT(LogiqxDATProps(header: Header(HeaderProps(name: datName, description: datName)), games: games))
    }

    private static func enrichLikeFiles(_ files: [File]) -> [File] {
        let crc32Map = combineLikeChecksums(files) { file in
            guard let crc = file.getCrc32(), file.getSize() > 0 else { return nil }
            return "\(crc)|\(file.getSize())"
        }
        let md5Map = combineLikeChecksums(files) { $0.getMd5() }
        let sha1Map = combineLikeChecksums(files) { $0.getSha1() }
        let sha256Map = combineLikeChecksums(files) { $0.getSha256() }

        return files.map { file in
            var enrichedFile = file
            for checksumProps in [
                crc32Map["\(file.getCrc32() ?? "")|\(file.getSize())"],
                md5Map[file.getMd5() ?? ""],
                sha1Map[file.getSha1() ?? ""],
                sha256Map[file.getSha256() ?? ""],
            ] {
                guard let checksumProps else { continue }
                enrichedFile = enrichedFile.withProps(FileProps(
                    filePath: enrichedFile.getFilePath(),
                    size: enrichedFile.getSize(),
                    crc32: checksumProps.crc32,
                    md5: checksumProps.md5,
                    sha1: checksumProps.sha1,
                    sha256: checksumProps.sha256
                ))
            }
            return enrichedFile
        }
    }

    private static func combineLikeChecksums(
        _ files: [File],
        keyFunc: (File) -> String?
    ) -> [String: ChecksumValues] {
        var grouped: [String: [File]] = [:]
        for file in files {
            guard let key = keyFunc(file) else { continue }
            grouped[key, default: []].append(file)
        }

        var result: [String: ChecksumValues] = [:]
        for (key, romFiles) in grouped {
            var checksums = ChecksumValues()
            for romFile in romFiles {
                checksums.crc32 = romFile.getCrc32() ?? checksums.crc32
                checksums.md5 = romFile.getMd5() ?? checksums.md5
                checksums.sha1 = romFile.getSha1() ?? checksums.sha1
                checksums.sha256 = romFile.getSha256() ?? checksums.sha256
            }
            result[key] = checksums
        }
        return result
    }

    private static func getGameName(_ file: File) -> String {
        var fileName = file.getExtractedFilePath()
        if let entry = file as? any ArchiveEntryProtocol {
            fileName = entry.getArchive().getFilePath()
            let ext = entry.getArchive().getExtension()
            if let extIdx = fileName.range(of: ext, options: [.backwards, .caseInsensitive]) {
                return String(fileName[..<extIdx.lowerBound]).split(separator: "/").last.map(String.init) ?? fileName
            }
        }

        let basename = (fileName as NSString).lastPathComponent
        return basename.replacingOccurrences(of: #"(\.[a-z0-9]+)+$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func inferArchiveEntries(_ romFiles: [File]) -> [(String, [File])] {
        prefixedLogger.trace(
            "inferring games from archives from \(IntlUtil.toLocaleString(romFiles.count)) file\(romFiles.count == 1 ? "" : "s")"
        )

        var archivePathsToArchiveEntries: [String: [File]] = [:]
        for file in romFiles {
            guard file is any ArchiveEntryProtocol else { continue }
            let key = "\(file.getFilePath())|\(String(describing: type(of: file)))"
            archivePathsToArchiveEntries[key, default: []].append(file)
        }

        let results = archivePathsToArchiveEntries.values.map { archiveEntries in
            (Self.getGameName(archiveEntries[0]), archiveEntries)
        }

        prefixedLogger.trace("inferred \(IntlUtil.toLocaleString(results.count)) games from archives")
        return results
    }

    private func inferBinCueFiles(_ romFiles: [File]) async throws -> [(String, [File])] {
        let rawFiles = romFiles.filter { !($0 is any ArchiveEntryProtocol) }
        prefixedLogger.trace(
            "inferring games from cue files from \(IntlUtil.toLocaleString(rawFiles.count)) non-archive\(rawFiles.count == 1 ? "" : "s")"
        )

        let rawFilePathsToFiles = Dictionary(uniqueKeysWithValues: rawFiles.map { ($0.getFilePath(), $0) })
        var results: [(String, [File])] = []

        for cueFile in rawFiles where cueFile.getExtractedFilePath().lowercased().hasSuffix(".cue") {
            guard let cueData = try? String(contentsOfFile: cueFile.getFilePath(), encoding: .utf8) else { continue }
            let binNames = Self.parseCueFileNames(cueData)
            let binFiles = binNames.compactMap { binName -> File? in
                let binPath = ((cueFile.getFilePath() as NSString).deletingLastPathComponent as NSString).appendingPathComponent(binName)
                return rawFilePathsToFiles[binPath]
            }
            guard !binFiles.isEmpty else { continue }
            results.append((Self.getGameName(cueFile), [cueFile] + binFiles))
        }

        prefixedLogger.trace("inferred \(IntlUtil.toLocaleString(results.count)) games from cue files")
        return results
    }

    private func inferGdiFiles(_ romFiles: [File]) async throws -> [(String, [File])] {
        let rawFiles = romFiles.filter { !($0 is any ArchiveEntryProtocol) }
        prefixedLogger.trace(
            "inferring games from gdi files from \(IntlUtil.toLocaleString(rawFiles.count)) non-archive\(rawFiles.count == 1 ? "" : "s")"
        )

        let rawFilePathsToFiles = Dictionary(uniqueKeysWithValues: rawFiles.map { ($0.getFilePath(), $0) })
        var results: [(String, [File])] = []

        for gdiFile in rawFiles where gdiFile.getExtractedFilePath().lowercased().hasSuffix(".gdi") {
            guard let gdiData = try? String(contentsOfFile: gdiFile.getFilePath(), encoding: .utf8) else { continue }
            let filePrefix = (gdiFile.getFilePath() as NSString).deletingPathExtension
            let prefixName = (filePrefix as NSString).lastPathComponent
            let gdiContents = gdiData
                .split(whereSeparator: { $0.isNewline })
                .filter { !$0.isEmpty }
                .map { $0.replacingOccurrences(of: prefixName, with: "track").replacingOccurrences(of: "\"", with: "") }
                .joined(separator: "\r\n") + "\r\n"

            let trackFilePaths = gdiContents
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                .split(whereSeparator: { $0.isNewline })
                .dropFirst()
                .compactMap { line -> String? in
                    let parts = line.split(separator: " ", omittingEmptySubsequences: true)
                    guard parts.count >= 5 else { return nil }
                    return String(parts[4])
                }

            let trackFiles = trackFilePaths.compactMap { trackFilePath -> File? in
                let path = ((gdiFile.getFilePath() as NSString).deletingLastPathComponent as NSString).appendingPathComponent(trackFilePath)
                return rawFilePathsToFiles[path]
            }
            guard !trackFiles.isEmpty else { continue }
            results.append((Self.getGameName(gdiFile), [gdiFile] + trackFiles))
        }

        prefixedLogger.trace("inferred \(IntlUtil.toLocaleString(results.count)) games from gdi files")
        return results
    }

    private func inferRawFiles(inputPath: String, romFiles: [File]) -> [(String, [File])] {
        prefixedLogger.trace(
            "inferring games from raw files from \(IntlUtil.toLocaleString(romFiles.count)) file\(romFiles.count == 1 ? "" : "s")"
        )

        var dirnamesToFileCounts: [String: Int] = [:]
        for romFile in romFiles {
            let dirname = (romFile.getFilePath() as NSString).deletingLastPathComponent
            dirnamesToFileCounts[dirname, default: 0] += 1
        }

        var results: [String: [File]] = [:]
        for file in romFiles where !(file is any ArchiveEntryProtocol) {
            let dirname = (file.getFilePath() as NSString).deletingLastPathComponent
            let gameName: String
            if dirname != inputPath,
               dirnamesToFileCounts.count > 1,
               (dirnamesToFileCounts[dirname] ?? 0) > 1 {
                gameName = (dirname as NSString).lastPathComponent
            } else {
                gameName = Self.getGameName(file)
            }
            results[gameName, default: []].append(file)
        }

        prefixedLogger.trace("inferred \(IntlUtil.toLocaleString(results.count)) games from raw files")
        return Array(results)
    }

    private static func parseCueFileNames(_ cueData: String) -> [String] {
        let filePattern = try! NSRegularExpression(pattern: #"^\s*FILE\s+"([^"]+)"\s+"#, options: [.caseInsensitive, .anchorsMatchLines])
        let nsRange = NSRange(cueData.startIndex..., in: cueData)
        return filePattern.matches(in: cueData, range: nsRange).compactMap { match in
            guard let range = Range(match.range(at: 1), in: cueData) else { return nil }
            return String(cueData[range])
        }
    }
}

private extension Array {
    func uniqued<T: Hashable>(by key: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(key($0)).inserted }
    }
}
