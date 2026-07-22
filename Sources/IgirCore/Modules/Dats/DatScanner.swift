import Foundation

private struct SmdbRow {
    let sha256: String
    let name: String
    let sha1: String
    let md5: String
    let crc: String
    let size: String?
}

/// Scan the DAT input directory for DAT files and return the internal model representation.
public final class DatScanner: Scanner {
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
            loggerPrefix: String(describing: DatScanner.self)
        )
    }

    public func scan() async throws -> [any DAT] {
        prefixedLogger.trace("scanning DAT files")
        progressBar.setSymbol(ProgressBarSymbol.fileScanning)
        progressBar.resetProgress(0)

        let datFilePaths = try await options.scanDatFilesWithoutExclusions { increment in
            self.progressBar.incrementTotal(increment)
        }
        guard !datFilePaths.isEmpty else { return [] }

        prefixedLogger.trace(
            "found \(IntlUtil.toLocaleString(datFilePaths.count)) DAT file\(datFilePaths.count == 1 ? "" : "s")"
        )
        progressBar.resetProgress(datFilePaths.count)

        prefixedLogger.trace("enumerating DAT archives")
        let datFiles = try await getUniqueFilesFromPaths(datFilePaths, checksumBitmask: .crc32)
        progressBar.resetProgress(datFiles.count)

        let downloadedDats = try await downloadDats(datFiles)
        progressBar.resetProgress(downloadedDats.count)
        let parsedDats = try await parseDatFiles(downloadedDats)

        prefixedLogger.trace("done scanning DAT files")
        return parsedDats
    }

    private func downloadDats(_ datFiles: [File]) async throws -> [File] {
        let datUrlFiles = datFiles.filter { $0.isURL() }
        guard !datUrlFiles.isEmpty else { return datFiles }

        prefixedLogger.trace(
            "downloading \(IntlUtil.toLocaleString(datUrlFiles.count)) DAT\(datUrlFiles.count == 1 ? "" : "s") from URL\(datUrlFiles.count == 1 ? "" : "s")"
        )
        progressBar.setName("Downloading DATs")
        progressBar.setSymbol(ProgressBarSymbol.datDownloading)

        var result: [File] = []
        for datFile in datFiles {
            if datFile.isURL() {
                do {
                    prefixedLogger.trace("\(datFile.toString()): downloading")
                    let downloadedDatFile = try await downloadDatUrl(datFile)
                    prefixedLogger.trace("\(datFile.toString()): downloaded to '\(downloadedDatFile.toString())'")
                    let files = try await getFilesFromPaths(
                        [downloadedDatFile.getFilePath()],
                        checksumBitmask: ChecksumBitmask.none.rawValue
                    )
                    result.append(contentsOf: files)
                } catch {
                    throw IgirException("failed to download '\(datFile.toString())': \(error)")
                }
            } else {
                result.append(datFile)
            }
        }
        return result
    }

    private func downloadDatUrl(_ datFile: File) async throws -> File {
        guard let url = URL(string: datFile.getFilePath()) else {
            throw IgirException("invalid URL: \(datFile.getFilePath())")
        }
        let (data, _) = try await URLSession.shared.data(from: url)
        let tempPath = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dat"))
        try data.write(to: URL(fileURLWithPath: tempPath))
        return try await File.fileOf(FileProps(filePath: tempPath, size: data.count))
    }

    private func parseDatFiles(_ datFiles: [File]) async throws -> [any DAT] {
        prefixedLogger.trace(
            "parsing \(IntlUtil.toLocaleString(datFiles.count)) DAT file\(datFiles.count == 1 ? "" : "s")"
        )
        guard !datFiles.isEmpty else { return [] }

        progressBar.setName("Parsing DATs")
        progressBar.setSymbol(ProgressBarSymbol.datParsing)

        let parsed = try await mappableSemaphore.map(datFiles) { datFile in
            self.progressBar.incrementInProgress(1)
            let childBar = self.progressBar.addChildBar(options: SingleBarOptions(
                name: datFile.toString(),
                total: datFile.getSize(),
                progressFormatter: { FsUtil.sizeReadable(Int64($0)) }
            ))
            defer { childBar.delete() }

            var dat: (any DAT)?
            do {
                dat = try await self.parseDatFile(datFile)
            } catch {
                self.prefixedLogger.warn("\(datFile.toString()): failed to parse DAT file: \(error)")
            }
            self.progressBar.incrementCompleted(1)

            if let dat, self.shouldFilterOut(dat) { return nil as (any DAT)? }
            return dat
        }

        return parsed
            .compactMap { $0 }
            .sorted { $0.getName().localizedCompare($1.getName()) == .orderedAscending }
    }

    private func parseDatFile(_ datFile: File) async throws -> (any DAT)? {
        var dat: (any DAT)?

        if dat == nil,
           !(datFile is any ArchiveEntryProtocol),
           FsUtil.isExecutable(datFile.getFilePath()) {
            dat = try await parseMameListxml(datFile)
        }

        if dat == nil {
            dat = try await datFile.createReadStream { readable in
                let fileContents = try readable.readToEnd() ?? Data()
                return try await self.parseDatContents(datFile: datFile, fileContents: fileContents)
            }
        }

        guard var resolvedDat = dat else { return nil }

        if resolvedDat.getGames().count == 1,
           resolvedDat.getGames()[0].getIsBios(),
           resolvedDat.getGames()[0].getRoms().count > 10 {
            let game = resolvedDat.getGames()[0]
            let splitGames = game.getRoms()
                .uniqued(by: { "\($0.getName())|\($0.hashCode())" })
                .map { rom -> Game in
                    let parsed = (rom.getName() as NSString).deletingPathExtension
                    let dir = (rom.getName() as NSString).deletingLastPathComponent
                    let gameName = dir.isEmpty ? parsed : (dir as NSString).appendingPathComponent(parsed)
                    return game.withProps(GameProps(name: gameName, roms: [rom]))
                }
            resolvedDat = resolvedDat.withGames(splitGames)
        }

        let size = resolvedDat.getGames().flatMap { $0.getRoms() }.reduce(0) { $0 + $1.getSize() }
        prefixedLogger.trace(
            "\(datFile.toString()): \(FsUtil.sizeReadable(Int64(size))) of \(IntlUtil.toLocaleString(resolvedDat.getGames().count)) game\(resolvedDat.getGames().count == 1 ? "" : "s"), \(IntlUtil.toLocaleString(resolvedDat.getParents().count)) parent\(resolvedDat.getParents().count == 1 ? "" : "s") parsed"
        )
        return resolvedDat
    }

    private func parseMameListxml(_ mameExecutable: File) async throws -> (any DAT)? {
        prefixedLogger.trace("\(mameExecutable.toString()): attempting to get ListXML from MAME executable")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: mameExecutable.getFilePath())
        process.arguments = ["-listxml"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw IgirException("exit code \(process.terminationStatus)")
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return try await parseDatContents(datFile: mameExecutable, fileContents: data)
        } catch {
            prefixedLogger.trace("\(mameExecutable.toString()): failed to get ListXML from MAME executable: \(error)")
            return nil
        }
    }

    private func parseDatContents(datFile: File, fileContents: some Collection<UInt8>) async throws -> (any DAT)? {
        if fileContents.isEmpty {
            prefixedLogger.trace("\(datFile.toString()): file is empty")
            return nil
        }

        let stringContents: String
        if let data = fileContents as? Data {
            stringContents = String(data: data, encoding: .utf8) ?? ""
        } else {
            stringContents = String(decoding: Data(fileContents), as: UTF8.self)
        }

        if let xmlDat = parseXmlDat(datFile, fileContents: stringContents) { return xmlDat }
        if let cmproDat = parseCmproDat(datFile, fileContents: stringContents) { return cmproDat }
        if let smdbParsed = try await parseSourceMaterialDatabase(datFile: datFile, fileContents: stringContents) { return smdbParsed }

        prefixedLogger.trace("\(datFile.toString()): failed to parse DAT file")
        return nil
    }

    private func parseXmlDat(_ datFile: File, fileContents: String) -> (any DAT)? {
        prefixedLogger.trace("\(datFile.toString()): attempting to parse \(FsUtil.sizeReadable(Int64(fileContents.utf8.count))) of XML")

        let datObject: DATObjectProps
        do {
            datObject = try DATObject.fromXmlString(fileContents)
        } catch {
            prefixedLogger.trace("\(datFile.toString()): failed to parse DAT XML: \(error.localizedDescription.replacingOccurrences(of: "\n", with: ", "))")
            return nil
        }

        prefixedLogger.trace("\(datFile.toString()): parsed XML, deserializing to DAT")

        if let datafile = datObject.datafile {
            return LogiqxDAT.fromObject(datafile, props: DATProps(filePath: datFile.getFilePath()))
        }
        if let mame = datObject.mame {
            return MameDAT.fromObject(mame, props: DATProps(filePath: datFile.getFilePath()))
        }
        if let softwarelists = datObject.softwarelists {
            return SoftwareListsDAT.fromObject(softwarelists, props: DATProps(filePath: datFile.getFilePath()))
        }
        if let softwarelist = datObject.softwarelist {
            return SoftwareListDAT.fromObject(softwarelist, props: DATProps(filePath: datFile.getFilePath()))
        }

        prefixedLogger.trace("\(datFile.toString()): parsed XML, but failed to find a known DAT root")
        return nil
    }

    private func parseCmproDat(_ datFile: File, fileContents: String) -> (any DAT)? {
        let validation = try! NSRegularExpression(pattern: #"^(clrmamepro|game|resource) \(\r?\n(\s.+\r?\n)+\)$"#, options: [.anchorsMatchLines])
        let range = NSRange(fileContents.startIndex..., in: fileContents)
        guard validation.firstMatch(in: fileContents, range: range) != nil else { return nil }

        prefixedLogger.trace("\(datFile.toString()): attempting to parse CMPro DAT")
        // CmProParser is not ported yet; CMPro DAT files are skipped.
        prefixedLogger.trace("\(datFile.toString()): CMPro DAT parsing not yet available")
        return nil
    }

    private func parseSourceMaterialDatabase(datFile: File, fileContents: String) async throws -> (any DAT)? {
        prefixedLogger.trace("\(datFile.toString()): attempting to parse SMDB")

        let rows: [SmdbRow]
        do {
            rows = try Self.parseSourceMaterialTsv(fileContents)
        } catch {
            prefixedLogger.trace("\(datFile.toString()): failed to parse SMDB: \(error)")
            return nil
        }

        guard !rows.isEmpty else {
            prefixedLogger.trace("\(datFile.toString()): failed to parse SMDB, file has no rows")
            return nil
        }

        prefixedLogger.trace("\(datFile.toString()): parsed SMDB, deserializing to DAT")

        let rowNamesToRows = GameGrouper.groupMultiDiscGames(rows) { row in
            row.name.replacingOccurrences(of: #"\.[^.]*$"#, with: "", options: .regularExpression)
        }

        let games = rowNamesToRows.map { gameName, groupedRows in
            let roms = groupedRows.map { row in
                ROM(ROMProps(
                    name: row.name,
                    size: Int(row.size?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? row.size! : "0") ?? 0,
                    crc32: row.crc,
                    md5: row.md5,
                    sha1: row.sha1,
                    sha256: row.sha256
                ))
            }
            return Game(GameProps(name: gameName, roms: roms, description: gameName))
        }

        let datName = datFile.getExtractedFilePath().split(separator: "/").last.map(String.init)?
            .replacingOccurrences(of: #"\.[^.]+$"#, with: "", options: .regularExpression) ?? datFile.getExtractedFilePath()
        return LogiqxDAT(LogiqxDATProps(
            filePath: datFile.getFilePath(),
            header: Header(HeaderProps(name: datName, description: datName)),
            games: games
        ))
    }

    private static func parseSourceMaterialTsv(_ fileContents: String) throws -> [SmdbRow] {
        var rows: [SmdbRow] = []
        let crcPattern = try NSRegularExpression(pattern: #"^[0-9a-f]{8}$"#, options: .caseInsensitive)
        let md5Pattern = try NSRegularExpression(pattern: #"^[0-9a-f]{32}$"#, options: .caseInsensitive)
        let sha1Pattern = try NSRegularExpression(pattern: #"^[0-9a-f]{40}$"#, options: .caseInsensitive)
        let sha256Pattern = try NSRegularExpression(pattern: #"^[0-9a-f]{64}$"#, options: .caseInsensitive)

        for line in fileContents.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 5 else { continue }
            let row = SmdbRow(
                sha256: parts[0],
                name: parts[1],
                sha1: parts[2],
                md5: parts[3],
                crc: parts[4],
                size: parts.count > 5 ? parts[5] : nil
            )
            guard !row.name.isEmpty else { continue }
            let crcRange = NSRange(row.crc.startIndex..., in: row.crc)
            let valid = crcPattern.firstMatch(in: row.crc, range: crcRange) != nil
                || md5Pattern.firstMatch(in: row.md5, range: NSRange(row.md5.startIndex..., in: row.md5)) != nil
                || sha1Pattern.firstMatch(in: row.sha1, range: NSRange(row.sha1.startIndex..., in: row.sha1)) != nil
                || sha256Pattern.firstMatch(in: row.sha256, range: NSRange(row.sha256.startIndex..., in: row.sha256)) != nil
            if valid { rows.append(row) }
        }
        return rows
    }

    private func shouldFilterOut(_ dat: any DAT) -> Bool {
        let datNameRegex = options.getDatNameRegex()
        if let datNameRegex, datNameRegex.allSatisfy({
            $0.firstMatch(in: dat.getName(), range: NSRange(dat.getName().startIndex..., in: dat.getName())) == nil
        }) {
            return true
        }

        if let datNameRegexExclude = options.getDatNameRegexExclude(),
           datNameRegexExclude.contains(where: {
               $0.firstMatch(in: dat.getName(), range: NSRange(dat.getName().startIndex..., in: dat.getName())) != nil
           }) {
            return true
        }

        guard let datDescription = dat.getDescription() else { return false }

        if let datDescriptionRegex = options.getDatDescriptionRegex(),
           datDescriptionRegex.allSatisfy({
               $0.firstMatch(in: datDescription, range: NSRange(datDescription.startIndex..., in: datDescription)) == nil
           }) {
            return true
        }

        if let datDescriptionRegexExclude = options.getDatDescriptionRegexExclude(),
           datDescriptionRegexExclude.contains(where: {
               $0.firstMatch(in: datDescription, range: NSRange(datDescription.startIndex..., in: datDescription)) != nil
           }) {
            return true
        }

        return false
    }
}

private extension Array {
    func uniqued(by keyFunc: (Element) -> String) -> [Element] {
        var seen = Set<String>()
        return filter { seen.insert(keyFunc($0)).inserted }
    }
}
