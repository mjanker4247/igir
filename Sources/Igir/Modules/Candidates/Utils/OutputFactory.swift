import Foundation

private struct ConsoleTokensJson: Decodable {
    struct ConsoleEntry: Decodable {
        let datNameRegex: String
        let extensions: [String]
        let tokens: [String: String?]
    }

    let consoles: [ConsoleEntry]
}

/// Parsed output path with archive entry path information.
public struct OutputPath: Sendable {
    public let base: String
    public let dir: String
    public let ext: String
    public let name: String
    public let root: String
    public let entryPath: String

    public init(base: String, dir: String, ext: String, name: String, root: String, entryPath: String) {
        self.base = base.replacingOccurrences(of: #"[\\/]"#, with: "/", options: .regularExpression)
        self.dir = dir.replacingOccurrences(of: #"[\\/]"#, with: "/", options: .regularExpression)
        self.ext = ext.replacingOccurrences(of: #"[\\/]"#, with: "/", options: .regularExpression)
        self.name = name.replacingOccurrences(of: #"[\\/]"#, with: "/", options: .regularExpression)
        self.root = root.replacingOccurrences(of: #"[\\/]"#, with: "/", options: .regularExpression)
        self.entryPath = entryPath
    }

    public func format() -> String {
        var path = dir
        if !name.isEmpty {
            path = (path as NSString).appendingPathComponent(name + ext)
        }
        path = path.replacingOccurrences(of: #"/{2,}"#, with: "/", options: .regularExpression)
        path = path.replacingOccurrences(of: #"[\\/]+$"#, with: "", options: .regularExpression)
        return path
    }
}

/// Factory for generating output paths for ROM files.
public enum OutputFactory {
    private static let leftoverTokenRegex = try! NSRegularExpression(pattern: #"\{[a-zA-Z]+\}"#)
    private static let tokenAliases = ["rocknix": "jelos"]
    private static var cachedConsoleTokens: [ConsoleTokens]?

    public static func getPath(
        options: Options,
        dat: any DAT,
        game: Game,
        rom: ROM,
        inputFile: File,
        romBasenames: [String]? = nil
    ) throws -> OutputPath {
        if !options.shouldWrite() && !options.shouldDir2Dat() && !options.shouldFixdat() {
            let filePath = inputFile.getFilePath()
            let entryPath = (inputFile as? ArchiveEntry<Archive>)?.getEntryPath() ?? ""
            return OutputPath(base: "", dir: filePath, ext: "", name: (filePath as NSString).lastPathComponent, root: "", entryPath: entryPath)
        }

        let name = getName(options: options, game: game, rom: rom, inputFile: inputFile)
        let ext = getExt(options: options, game: game, rom: rom, inputFile: inputFile)
        let basename = name + ext

        return OutputPath(
            base: "",
            dir: (try getDir(options: options, dat: dat, game: game, inputFile: inputFile, romBasename: basename, romBasenames: romBasenames) as NSString).standardizingPath,
            ext: ext,
            name: name,
            root: "",
            entryPath: getEntryPath(options: options, game: game, rom: rom, inputFile: inputFile)
        )
    }

    private static func getDir(
        options: Options,
        dat: any DAT,
        game: Game?,
        inputFile: File?,
        romBasename: String?,
        romBasenames: [String]?
    ) throws -> String {
        var output = options.getOutput()
        output = FsUtil.makeLegal(try replaceTokensInOutputPath(
            options: options,
            outputPath: output,
            dat: dat,
            inputRomPath: inputFile?.getFilePath(),
            game: game,
            outputRomFilename: romBasename
        ))

        if options.getDirMirror(),
           !options.getInputPaths().isEmpty,
           !(inputFile is ZeroSizeFile),
           let inputPath = inputFile?.getFilePath() {
            var mirroredFilePath = inputPath
            for input in options.getInputPaths() {
                let resolved = (input as NSString).standardizingPath
                let escaped = NSRegularExpression.escapedPattern(for: resolved)
                let pattern = try! NSRegularExpression(pattern: "^\(escaped)[\\\\/]?")
                mirroredFilePath = pattern.stringByReplacingMatches(
                    in: mirroredFilePath,
                    range: NSRange(mirroredFilePath.startIndex..., in: mirroredFilePath),
                    withTemplate: ""
                )
            }
            let mirroredDirPath = (mirroredFilePath as NSString).deletingLastPathComponent
            output = (output as NSString).appendingPathComponent(mirroredDirPath)
        }

        if options.getDirDatMirror(),
           !options.getDatPaths().isEmpty,
           let datFilePath = dat.getFilePath() {
            var mirroredFilePath = (datFilePath as NSString).standardizingPath
            for datPath in options.getDatPaths() {
                let resolved = (datPath as NSString).standardizingPath
                let escaped = NSRegularExpression.escapedPattern(for: resolved)
                let pattern = try! NSRegularExpression(pattern: "^\(escaped)[\\\\/]?")
                mirroredFilePath = pattern.stringByReplacingMatches(
                    in: mirroredFilePath,
                    range: NSRange(mirroredFilePath.startIndex..., in: mirroredFilePath),
                    withTemplate: ""
                )
            }
            let mirroredDirPath = (mirroredFilePath as NSString).deletingLastPathComponent
            output = (output as NSString).appendingPathComponent(mirroredDirPath)
        }

        if options.getDirDatName(), !dat.getName().isEmpty {
            output = (output as NSString).appendingPathComponent(dat.getName())
        }
        if options.getDirDatDescription(), let description = dat.getDescription(), !description.isEmpty {
            output = (output as NSString).appendingPathComponent(description)
        }

        if let dirLetter = getDirLetterParsed(options: options, romBasename: romBasename, romBasenames: romBasenames) {
            output = (output as NSString).appendingPathComponent(dirLetter)
        }

        return FsUtil.makeLegal(output)
    }

    private static func replaceTokensInOutputPath(
        options: Options,
        outputPath: String,
        dat: any DAT,
        inputRomPath: String?,
        game: Game?,
        outputRomFilename: String?
    ) throws -> String {
        var result = outputPath
        result = replaceGameTokens(result, game: game)
        result = replaceDatTokens(result, dat: dat)
        result = replaceInputTokens(result, inputRomPath: inputRomPath)
        result = replaceOutputTokens(result, options: options, outputRomFilename: outputRomFilename)
        result = replaceConsoleTokens(result, options: options, dat: dat, outputRomFilename: outputRomFilename)

        let leftoverRange = NSRange(result.startIndex..., in: result)
        let leftoverTokens = leftoverTokenRegex.matches(in: result, range: leftoverRange).compactMap { match -> String? in
            guard let range = Range(match.range, in: result) else { return nil }
            return String(result[range])
        }
        if !leftoverTokens.isEmpty {
            throw TokenReplacementException(
                "failed to replace output token\(leftoverTokens.count == 1 ? "" : "s"): \(leftoverTokens.joined(separator: ", "))"
            )
        }
        return result
    }

    private static func replaceGameTokens(_ input: String, game: Game?) -> String {
        guard let game else { return input }
        var output = input
        if let region = game.getRegions().first { output = output.replacingOccurrences(of: "{region}", with: region) }
        if let language = game.getLanguages().first { output = output.replacingOccurrences(of: "{language}", with: language) }
        output = output.replacingOccurrences(of: "{type}", with: game.getGameType().rawValue)
        if let genre = game.getGenre() { output = output.replacingOccurrences(of: "{genre}", with: genre) }
        if let category = game.getCategories().first { output = output.replacingOccurrences(of: "{category}", with: category) }
        return output
    }

    private static func replaceDatTokens(_ input: String, dat: any DAT) -> String {
        var output = input
        output = output.replacingOccurrences(of: "{datName}", with: dat.getName().replacingOccurrences(of: #"[\\/]"#, with: "_", options: .regularExpression))
        if let description = dat.getDescription() {
            output = output.replacingOccurrences(of: "{datDescription}", with: description.replacingOccurrences(of: #"[\\/]"#, with: "_", options: .regularExpression))
        }
        return output
    }

    private static func replaceInputTokens(_ input: String, inputRomPath: String?) -> String {
        guard let inputRomPath else { return input }
        let relativeDir = FileManager.default.currentDirectoryPath
        let dir = (inputRomPath as NSString).deletingLastPathComponent
        let relative = (dir as NSString).standardizingPath.replacingOccurrences(of: relativeDir, with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return input.replacingOccurrences(of: "{inputDirname}", with: relative)
    }

    private static func replaceOutputTokens(_ input: String, options: Options, outputRomFilename: String?) -> String {
        if outputRomFilename == nil && options.getFixExtension() == .never { return input }
        let parsed = (outputRomFilename ?? "") as NSString
        let ext = parsed.pathExtension
        return input
            .replacingOccurrences(of: "{outputBasename}", with: parsed.lastPathComponent)
            .replacingOccurrences(of: "{outputName}", with: parsed.deletingPathExtension)
            .replacingOccurrences(of: "{outputExt}", with: ext.isEmpty ? "-" : ext)
    }

    private static func loadTokensFile(_ filePath: String?) -> [ConsoleTokens] {
        if cachedConsoleTokens != nil && filePath == nil { return cachedConsoleTokens! }

        let data: Data
        if let filePath {
            data = (try? Data(contentsOf: URL(fileURLWithPath: filePath))) ?? Data()
        } else if let bundled = Bundle.module.url(
            forResource: "ConsoleTokens",
            withExtension: "json",
            subdirectory: "Modules/Candidates/Utils"
        ) {
            data = (try? Data(contentsOf: bundled)) ?? Data()
        } else {
            let fallback = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("ConsoleTokens.json")
            data = (try? Data(contentsOf: fallback)) ?? Data()
        }

        let decoded = (try? JSONDecoder().decode(ConsoleTokensJson.self, from: data)) ?? ConsoleTokensJson(consoles: [])
        let tokens = decoded.consoles.compactMap { entry -> ConsoleTokens? in
            guard let slash = entry.datNameRegex.lastIndex(of: "/") else { return nil }
            let patternStart = entry.datNameRegex.index(after: entry.datNameRegex.startIndex)
            let pattern = String(entry.datNameRegex[patternStart..<slash])
            let flagsStr = String(entry.datNameRegex[entry.datNameRegex.index(after: slash)...])
            var options: NSRegularExpression.Options = []
            if flagsStr.contains("i") { options.insert(.caseInsensitive) }
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
            var tokensMap = entry.tokens.compactMapValues { $0 }
            for (primary, alias) in tokenAliases {
                if let value = tokensMap[primary], tokensMap[alias] == nil {
                    tokensMap[alias] = value
                }
            }
            return ConsoleTokens(datRegex: regex, extensions: entry.extensions, tokens: tokensMap)
        }

        if filePath == nil { cachedConsoleTokens = tokens }
        return tokens
    }

    private static func replaceConsoleTokens(
        _ input: String,
        options: Options,
        dat: any DAT,
        outputRomFilename: String?
    ) -> String {
        guard let outputRomFilename else { return input }
        let outputTokensFile = loadTokensFile(options.getOutputConsoleTokens())
        let outputTokens = getConsoleTokensForDatName(outputTokensFile, dat.getName())
            ?? getConsoleTokensForFilename(outputTokensFile, outputRomFilename)
        guard let outputTokens else { return input }

        var output = input
        for (key, value) in outputTokens.getTokens() {
            output = output.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return output
    }

    private static func getConsoleTokensForFilename(_ outputTokensFile: [ConsoleTokens], _ filePath: String) -> ConsoleTokens? {
        let fileExtension = ((filePath as NSString).pathExtension).lowercased()
        return outputTokensFile.last { $0.getExtensions().contains(fileExtension) }
    }

    private static func getConsoleTokensForDatName(_ outputTokensFile: [ConsoleTokens], _ datName: String) -> ConsoleTokens? {
        outputTokensFile.last { $0.getDatRegex().firstMatch(in: datName, range: NSRange(datName.startIndex..., in: datName)) != nil }
    }

    private static func getDirLetterParsed(options: Options, romBasename: String?, romBasenames: [String]?) -> String? {
        guard let romBasename, options.getDirLetter() else { return nil }

        var lettersToFilenames: [String: Set<String>] = [:]
        for filename in romBasenames ?? [romBasename] {
            let parsed = (filename as NSString).deletingPathExtension
            var letters = String(parsed.prefix(max(0, options.getDirLetterCount()))).uppercased()
            letters = letters.padding(toLength: options.getDirLetterCount(), withPad: "A", startingAt: 0)
            letters = letters.replacingOccurrences(of: "[^A-Z0-9]", with: "#", options: .regularExpression)
            if !options.getDirLetterGroup() {
                letters = letters.replacingOccurrences(of: "[^A-Z]", with: "#", options: .regularExpression)
            }
            lettersToFilenames[letters, default: []].insert(filename)
        }

        if options.getDirLetterGroup() {
            lettersToFilenames = groupLetterTuples(lettersToFilenames, options: options)
        }

        if options.getDirLetterLimit() > 0 {
            lettersToFilenames = splitLetterDirectories(lettersToFilenames, limit: options.getDirLetterLimit())
        }

        return lettersToFilenames.first { $0.value.contains(romBasename) }?.key
    }

    private static func groupLetterTuples(_ lettersToFilenames: [String: Set<String>], options: Options) -> [String: Set<String>] {
        let flatTuples = lettersToFilenames
            .sorted { $0.key.localizedCompare($1.key) == .orderedAscending }
            .flatMap { letter, filenames -> [(String, Set<String>)] in
                var subPaths: [String: [String]] = [:]
                for filename in filenames {
                    let subPath = filename.replacingOccurrences(of: #"[\\/].+$"#, with: "", options: .regularExpression)
                    subPaths[subPath, default: []].append(filename)
                }
                return subPaths.keys.sorted().map { ($0, Set(subPaths[$0] ?? [])) }.map { (letter, $0.1) }
            }

        let limit = options.getDirLetterLimit()
        var groups: [[(String, Set<String>)]] = []
        var current: [(String, Set<String>)] = []
        var currentLetter: String?
        for tuple in flatTuples {
            if !current.isEmpty && current.count + 1 > limit {
                groups.append(current)
                current = []
            }
            if currentLetter != tuple.0 && !current.isEmpty && current.count + 1 > limit {
                groups.append(current)
                current = []
            }
            current.append(tuple)
            currentLetter = tuple.0
        }
        if !current.isEmpty { groups.append(current) }

        var result: [String: Set<String>] = [:]
        for group in groups {
            guard let first = group.first, let last = group.last else { continue }
            let letterRange = first.0 == last.0 ? first.0 : "\(first.0)-\(last.0)"
            var filenames = result[letterRange, default: []]
            for (_, set) in group { filenames.formUnion(set) }
            result[letterRange] = filenames
        }
        return result
    }

    private static func splitLetterDirectories(_ lettersToFilenames: [String: Set<String>], limit: Int) -> [String: Set<String>] {
        var lettersMap: [String: Set<String>] = [:]
        for (letter, filenames) in lettersToFilenames {
            var subPaths: [String: [String]] = [:]
            for filename in filenames {
                let subPath = filename.replacingOccurrences(of: #"[\\/].+$"#, with: "", options: .regularExpression)
                subPaths[subPath, default: []].append(filename)
            }
            if subPaths.count <= limit {
                lettersMap[letter] = filenames
                continue
            }
            let subPathsSorted = subPaths.keys.sorted()
            for chunkStart in stride(from: 0, to: subPathsSorted.count, by: limit) {
                let chunk = subPathsSorted[chunkStart..<min(chunkStart + limit, subPathsSorted.count)]
                let files = chunk.flatMap { subPaths[$0] ?? [] }
                lettersMap["\(letter)\(chunkStart / limit + 1)"] = Set(files)
            }
        }
        return lettersMap
    }

    private static func getName(options: Options, game: Game, rom: ROM, inputFile: File) -> String {
        let basename = getOutputFileBasename(options: options, game: game, rom: rom, inputFile: inputFile)
        let parsedDir = (basename as NSString).deletingLastPathComponent
        let parsedName = (basename as NSString).lastPathComponent
        var output = (basename as NSString).deletingPathExtension
        if parsedDir != "." && !parsedDir.isEmpty {
            output = (parsedDir as NSString).appendingPathComponent((basename as NSString).deletingPathExtension)
        }

        let hasMultipleFiles = game.getRoms().count + (options.getExcludeDisks() ? 0 : game.getDisks().count) > 1

        if rom is Disk {
            if options.shouldZip() || options.getDirGameSubdir() == .always ||
                (options.getDirGameSubdir() == .multiple && hasMultipleFiles) {
                output = (game.getName() as NSString).appendingPathComponent(output)
            }
            return output
        }

        let ext = (basename as NSString).pathExtension
        if (options.getDirGameSubdir() == .multiple && hasMultipleFiles &&
            !(game.getName().contains("/") && rom.getName().contains("/")) &&
            !FileFactory.isExtensionArchive(".\(ext)") && !(inputFile is ArchiveFile)) ||
            options.getDirGameSubdir() == .always ||
            game is MergedDiscGame {
            output = (game.getName() as NSString).appendingPathComponent(output)
        }
        return output
    }

    private static func getExt(options: Options, game: Game, rom: ROM, inputFile: File) -> String {
        let basename = getOutputFileBasename(options: options, game: game, rom: rom, inputFile: inputFile)
        let ext = (basename as NSString).pathExtension
        return ext.isEmpty ? "" : ".\(ext)"
    }

    private static func getOutputFileBasename(options: Options, game: Game, rom: ROM, inputFile: File) -> String {
        if options.shouldZipRom(rom) {
            return "\(game.getName()).zip"
        }

        let romBasename = getRomBasename(rom: rom, inputFile: inputFile)
        if !(inputFile is ArchiveEntry<Archive> || inputFile is ArchiveFile) || options.shouldExtract() || rom is Disk {
            return romBasename
        }

        let oldExtPattern = try! NSRegularExpression(pattern: #"[^.]+((\.[a-zA-Z0-9]+)+)$"#)
        let filePath = inputFile.getFilePath()
        let oldExt: String
        if let match = oldExtPattern.firstMatch(in: filePath, range: NSRange(filePath.startIndex..., in: filePath)),
           let range = Range(match.range(at: 1), in: filePath) {
            oldExt = String(filePath[range])
        } else if let archiveFile = inputFile as? ArchiveFile {
            oldExt = archiveFile.getArchive().getExtension()
        } else if let entry = inputFile as? ArchiveEntry<Archive> {
            oldExt = entry.getArchive().getExtension()
        } else {
            oldExt = ""
        }

        let gameName: String
        if let merged = game as? MergedDiscGame {
            gameName = merged.getSubGames().first { subGame in
                subGame.getRoms().contains { $0.getName() == rom.getName() }
            }?.getName() ?? game.getName()
        } else {
            gameName = game.getName()
        }

        let oldExtSub = oldExt.split(separator: ".").dropLast().joined(separator: ".")
        if !oldExtSub.isEmpty && gameName.hasSuffix(oldExtSub) {
            return String(gameName.dropLast(oldExtSub.count)) + oldExt
        }
        return gameName + oldExt
    }

    private static func getEntryPath(options: Options, game: Game, rom: ROM, inputFile: File) -> String {
        let romBasename = getRomBasename(rom: rom, inputFile: inputFile)
        guard options.shouldZipRom(rom) else { return romBasename }
        let gameNameSanitized = game.getName().replacingOccurrences(of: "\\", with: "/")
        let prefix = (gameNameSanitized as NSString).deletingLastPathComponent
        if prefix.isEmpty || prefix == "." { return romBasename }
        return romBasename.replacingOccurrences(of: "\(prefix)/", with: "")
    }

    private static func getRomBasename(rom: ROM, inputFile: File) -> String {
        if rom is Disk {
            return rom.getName().replacingOccurrences(of: #"\.chd$"#, with: "", options: [.regularExpression, .caseInsensitive]) + ".chd"
        }

        var name = rom.getName().replacingOccurrences(of: "\\", with: "/")
        if let header = inputFile.getFileHeader(), (name as NSString).pathExtension.isEmpty == false {
            let base = (name as NSString).deletingPathExtension
            name = base + header.getHeaderlessFileExtension()
        } else if let header = inputFile.getFileHeader() {
            let ext = header.getHeaderlessFileExtension()
            if !ext.isEmpty && !(name as NSString).pathExtension.isEmpty {
                name = (name as NSString).deletingPathExtension + ext
            }
        }
        return name
    }
}
