import Foundation

public struct OptionsProps: Codable, Sendable {
    public var commands: [String]?
    public var input: [String]?
    public var inputExclude: [String]?
    public var inputChecksumQuick: Bool?
    public var inputChecksumMin: String?
    public var inputChecksumMax: String?
    public var inputChecksumArchives: String?
    public var dat: [String]?
    public var datExclude: [String]?
    public var datNameRegex: String?
    public var datNameRegexExclude: String?
    public var datDescriptionRegex: String?
    public var datDescriptionRegexExclude: String?
    public var datCombine: Bool?
    public var datIgnoreParentClone: Bool?
    public var patch: [String]?
    public var patchExclude: [String]?
    public var patchOnly: Bool?
    public var output: String?
    public var dirMirror: Bool?
    public var dirDatMirror: Bool?
    public var dirDatName: Bool?
    public var dirDatDescription: Bool?
    public var dirLetter: Bool?
    public var dirLetterCount: Int?
    public var dirLetterLimit: Int?
    public var dirLetterGroup: Bool?
    public var dirGameSubdir: String?
    public var outputConsoleTokens: String?
    public var fixExtension: String?
    public var overwrite: Bool?
    public var overwriteInvalid: Bool?
    public var writeRetry: Int?
    public var moveDeleteDirs: String?
    public var cleanExclude: [String]?
    public var cleanBackup: String?
    public var cleanDryRun: Bool?
    public var zipFormat: String?
    public var zipExclude: String?
    public var zipDatName: Bool?
    public var linkMode: String?
    public var symlinkRelative: Bool?
    public var header: String?
    public var removeHeaders: [String]?
    public var trimmedGlob: String?
    public var trimScanFiles: String?
    public var trimScanArchives: Bool?
    public var trimAddPadding: Bool?
    public var mergeRoms: String?
    public var mergeDiscs: Bool?
    public var excludeDisks: Bool?
    public var allowExcessSets: Bool?
    public var allowIncompleteSets: Bool?
    public var filterRegex: String?
    public var filterRegexExclude: String?
    public var filterLanguage: [String]?
    public var filterRegion: [String]?
    public var filterCategoryRegex: String?
    public var noBios: Bool?
    public var onlyBios: Bool?
    public var noDevice: Bool?
    public var onlyDevice: Bool?
    public var noUnlicensed: Bool?
    public var onlyUnlicensed: Bool?
    public var onlyRetail: Bool?
    public var noDebug: Bool?
    public var onlyDebug: Bool?
    public var noDemo: Bool?
    public var onlyDemo: Bool?
    public var noBeta: Bool?
    public var onlyBeta: Bool?
    public var noSample: Bool?
    public var onlySample: Bool?
    public var noPrototype: Bool?
    public var onlyPrototype: Bool?
    public var noProgram: Bool?
    public var onlyProgram: Bool?
    public var noAftermarket: Bool?
    public var onlyAftermarket: Bool?
    public var noHomebrew: Bool?
    public var onlyHomebrew: Bool?
    public var noUnverified: Bool?
    public var onlyUnverified: Bool?
    public var noBad: Bool?
    public var onlyBad: Bool?
    public var single: Bool?
    public var preferGameRegex: String?
    public var preferRomRegex: String?
    public var preferVerified: Bool?
    public var preferGood: Bool?
    public var preferLanguage: [String]?
    public var preferRegion: [String]?
    public var preferRevision: String?
    public var preferRetail: Bool?
    public var preferParent: Bool?
    public var preferFiletype: String?
    public var preferFilenameRegex: String?
    public var playlistMode: String?
    public var playlistExtensions: [String]?
    public var dir2datOutput: String?
    public var fixdatOutput: String?
    public var reportOutput: String?
    public var datThreads: Int?
    public var readerThreads: Int?
    public var writerThreads: Int?
    public var tempDir: String?
    public var disableCache: Bool?
    public var cachePath: String?
    public var verbose: Int?
    public var debugLog: String?
    public var help: Bool?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case commands = "_"
        case input, inputExclude, inputChecksumQuick, inputChecksumMin, inputChecksumMax
        case inputChecksumArchives, dat, datExclude, datNameRegex, datNameRegexExclude
        case datDescriptionRegex, datDescriptionRegexExclude, datCombine, datIgnoreParentClone
        case patch, patchExclude, patchOnly, output, dirMirror, dirDatMirror, dirDatName
        case dirDatDescription, dirLetter, dirLetterCount, dirLetterLimit, dirLetterGroup
        case dirGameSubdir, outputConsoleTokens, fixExtension, overwrite, overwriteInvalid
        case writeRetry, moveDeleteDirs, cleanExclude, cleanBackup, cleanDryRun
        case zipFormat, zipExclude, zipDatName, linkMode, symlinkRelative, header
        case removeHeaders, trimmedGlob, trimScanFiles, trimScanArchives, trimAddPadding
        case mergeRoms, mergeDiscs, excludeDisks, allowExcessSets, allowIncompleteSets
        case filterRegex, filterRegexExclude, filterLanguage, filterRegion, filterCategoryRegex
        case noBios, onlyBios, noDevice, onlyDevice, noUnlicensed, onlyUnlicensed, onlyRetail
        case noDebug, onlyDebug, noDemo, onlyDemo, noBeta, onlyBeta, noSample, onlySample
        case noPrototype, onlyPrototype, noProgram, onlyProgram, noAftermarket, onlyAftermarket
        case noHomebrew, onlyHomebrew, noUnverified, onlyUnverified, noBad, onlyBad, single
        case preferGameRegex, preferRomRegex, preferVerified, preferGood, preferLanguage
        case preferRegion, preferRevision, preferRetail, preferParent, preferFiletype
        case preferFilenameRegex, playlistMode, playlistExtensions, dir2datOutput, fixdatOutput
        case reportOutput, datThreads, readerThreads, writerThreads, tempDir, disableCache
        case cachePath, verbose, debugLog, help
    }
}

/// All options for a single app invocation.
public final class Options: Codable, @unchecked Sendable {
    public let commands: [String]
    public let input: [String]
    public let inputExclude: [String]
    public let inputChecksumQuick: Bool
    public let inputChecksumMin: String?
    public let inputChecksumMax: String?
    public let inputChecksumArchives: String?
    public let dat: [String]
    public let datExclude: [String]
    public let datNameRegex: String?
    public let datNameRegexExclude: String?
    public let datDescriptionRegex: String?
    public let datDescriptionRegexExclude: String?
    public let datCombine: Bool
    public let datIgnoreParentClone: Bool
    public let patch: [String]
    public let patchExclude: [String]
    public let patchOnly: Bool
    public let output: String?
    public let dirMirror: Bool
    public let dirDatMirror: Bool
    public let dirDatName: Bool
    public let dirDatDescription: Bool
    public let dirLetter: Bool
    public let dirLetterCount: Int
    public let dirLetterLimit: Int
    public let dirLetterGroup: Bool
    public let dirGameSubdir: String?
    public let outputConsoleTokens: String?
    public let fixExtension: String?
    public let overwrite: Bool
    public let overwriteInvalid: Bool
    public let writeRetry: Int
    public let moveDeleteDirs: String?
    public let cleanExclude: [String]
    public let cleanBackup: String?
    public let cleanDryRun: Bool
    public let zipFormat: String?
    public let zipExclude: String
    public let zipDatName: Bool
    public let linkMode: String?
    public let symlinkRelative: Bool
    public let header: String?
    public let removeHeaders: [String]?
    public let trimmedGlob: String?
    public let trimScanFiles: String?
    public let trimScanArchives: Bool
    public let trimAddPadding: Bool
    public let mergeRoms: String?
    public let mergeDiscs: Bool
    public let excludeDisks: Bool
    public let allowExcessSets: Bool
    public let allowIncompleteSets: Bool
    public let filterRegex: String?
    public let filterRegexExclude: String?
    public let filterLanguage: [String]
    public let filterRegion: [String]
    public let filterCategoryRegex: String?
    public let noBios: Bool
    public let onlyBios: Bool
    public let noDevice: Bool
    public let onlyDevice: Bool
    public let noUnlicensed: Bool
    public let onlyUnlicensed: Bool
    public let onlyRetail: Bool
    public let noDebug: Bool
    public let onlyDebug: Bool
    public let noDemo: Bool
    public let onlyDemo: Bool
    public let noBeta: Bool
    public let onlyBeta: Bool
    public let noSample: Bool
    public let onlySample: Bool
    public let noPrototype: Bool
    public let onlyPrototype: Bool
    public let noProgram: Bool
    public let onlyProgram: Bool
    public let noAftermarket: Bool
    public let onlyAftermarket: Bool
    public let noHomebrew: Bool
    public let onlyHomebrew: Bool
    public let noUnverified: Bool
    public let onlyUnverified: Bool
    public let noBad: Bool
    public let onlyBad: Bool
    public let single: Bool
    public let preferGameRegex: String?
    public let preferRomRegex: String?
    public let preferVerified: Bool
    public let preferGood: Bool
    public let preferLanguage: [String]
    public let preferRegion: [String]
    public let preferRevision: String?
    public let preferRetail: Bool
    public let preferParent: Bool
    public let preferFiletype: String?
    public let preferFilenameRegex: String?
    public let playlistMode: String?
    public let playlistExtensions: [String]
    public let dir2datOutput: String?
    public let fixdatOutput: String?
    public let reportOutput: String
    public let datThreads: Int
    public let readerThreads: Int
    public let writerThreads: Int
    public let tempDir: String
    public let disableCache: Bool
    public let cachePath: String?
    public let verbose: Int
    public let debugLog: String?
    public let help: Bool

    public init(_ options: OptionsProps = OptionsProps()) {
        func normPath(_ p: String) -> String { p.replacingOccurrences(of: "[\\\\/]", with: "/", options: .regularExpression) }
        commands = options.commands ?? []
        input = (options.input ?? []).map(normPath)
        inputExclude = (options.inputExclude ?? []).map(normPath)
        inputChecksumQuick = options.inputChecksumQuick ?? false
        inputChecksumMin = options.inputChecksumMin
        inputChecksumMax = options.inputChecksumMax
        inputChecksumArchives = options.inputChecksumArchives
        dat = (options.dat ?? []).map { UrlUtil.canParse($0) ? $0 : normPath($0) }
        datExclude = (options.datExclude ?? []).map(normPath)
        datNameRegex = options.datNameRegex
        datNameRegexExclude = options.datNameRegexExclude
        datDescriptionRegex = options.datDescriptionRegex
        datDescriptionRegexExclude = options.datDescriptionRegexExclude
        datCombine = options.datCombine ?? false
        datIgnoreParentClone = options.datIgnoreParentClone ?? false
        patch = (options.patch ?? []).map(normPath)
        patchExclude = (options.patchExclude ?? []).map(normPath)
        patchOnly = options.patchOnly ?? false
        output = options.output.map { ($0 as NSString).standardizingPath }
        dirMirror = options.dirMirror ?? false
        dirDatMirror = options.dirDatMirror ?? false
        dirDatName = options.dirDatName ?? false
        dirDatDescription = options.dirDatDescription ?? false
        dirLetter = options.dirLetter ?? false
        dirLetterCount = options.dirLetterCount ?? 0
        dirLetterLimit = options.dirLetterLimit ?? 0
        dirLetterGroup = options.dirLetterGroup ?? false
        dirGameSubdir = options.dirGameSubdir
        outputConsoleTokens = options.outputConsoleTokens
        fixExtension = options.fixExtension
        overwrite = options.overwrite ?? false
        overwriteInvalid = options.overwriteInvalid ?? false
        writeRetry = max(options.writeRetry ?? 0, 0)
        moveDeleteDirs = options.moveDeleteDirs
        cleanExclude = (options.cleanExclude ?? []).map(normPath)
        cleanBackup = options.cleanBackup.map { ($0 as NSString).standardizingPath }
        cleanDryRun = options.cleanDryRun ?? false
        zipFormat = options.zipFormat
        zipExclude = options.zipExclude ?? ""
        zipDatName = options.zipDatName ?? false
        linkMode = options.linkMode
        symlinkRelative = options.symlinkRelative ?? false
        header = options.header
        removeHeaders = options.removeHeaders
        trimmedGlob = options.trimmedGlob
        trimScanFiles = options.trimScanFiles
        trimScanArchives = options.trimScanArchives ?? false
        trimAddPadding = options.trimAddPadding ?? false
        mergeRoms = options.mergeRoms
        mergeDiscs = options.mergeDiscs ?? false
        excludeDisks = options.excludeDisks ?? false
        allowExcessSets = options.allowExcessSets ?? false
        allowIncompleteSets = options.allowIncompleteSets ?? false
        filterRegex = options.filterRegex
        filterRegexExclude = options.filterRegexExclude
        filterLanguage = options.filterLanguage ?? []
        filterRegion = options.filterRegion ?? []
        filterCategoryRegex = options.filterCategoryRegex
        noBios = options.noBios ?? false
        onlyBios = options.onlyBios ?? false
        noDevice = options.noDevice ?? false
        onlyDevice = options.onlyDevice ?? false
        noUnlicensed = options.noUnlicensed ?? false
        onlyUnlicensed = options.onlyUnlicensed ?? false
        onlyRetail = options.onlyRetail ?? false
        noDebug = options.noDebug ?? false
        onlyDebug = options.onlyDebug ?? false
        noDemo = options.noDemo ?? false
        onlyDemo = options.onlyDemo ?? false
        noBeta = options.noBeta ?? false
        onlyBeta = options.onlyBeta ?? false
        noSample = options.noSample ?? false
        onlySample = options.onlySample ?? false
        noPrototype = options.noPrototype ?? false
        onlyPrototype = options.onlyPrototype ?? false
        noProgram = options.noProgram ?? false
        onlyProgram = options.onlyProgram ?? false
        noAftermarket = options.noAftermarket ?? false
        onlyAftermarket = options.onlyAftermarket ?? false
        noHomebrew = options.noHomebrew ?? false
        onlyHomebrew = options.onlyHomebrew ?? false
        noUnverified = options.noUnverified ?? false
        onlyUnverified = options.onlyUnverified ?? false
        noBad = options.noBad ?? false
        onlyBad = options.onlyBad ?? false
        single = options.single ?? false
        preferGameRegex = options.preferGameRegex
        preferRomRegex = options.preferRomRegex
        preferVerified = options.preferVerified ?? false
        preferGood = options.preferGood ?? false
        preferLanguage = options.preferLanguage ?? []
        preferRegion = options.preferRegion ?? []
        preferRevision = options.preferRevision
        preferRetail = options.preferRetail ?? false
        preferParent = options.preferParent ?? false
        preferFiletype = options.preferFiletype
        preferFilenameRegex = options.preferFilenameRegex
        playlistMode = options.playlistMode
        playlistExtensions = options.playlistExtensions ?? []
        dir2datOutput = options.dir2datOutput.map { ($0 as NSString).standardizingPath }
        fixdatOutput = options.fixdatOutput.map { ($0 as NSString).standardizingPath }
        reportOutput = (options.reportOutput ?? FileManager.default.currentDirectoryPath as String)
        datThreads = max(options.datThreads ?? 1, 1)
        readerThreads = max(options.readerThreads ?? 1, 1)
        writerThreads = max(options.writerThreads ?? 1, 1)
        tempDir = (options.tempDir ?? Temp.getTempDir() as String)
        disableCache = options.disableCache ?? false
        cachePath = options.cachePath
        verbose = options.verbose ?? 0
        debugLog = options.debugLog
        help = options.help ?? false
    }

    public static func fromObject(_ obj: [String: Any]) -> Options {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let decoded = try? JSONDecoder().decode(OptionsProps.self, from: data) else {
            return Options()
        }
        return Options(decoded)
    }

    public func toObject() -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(asProps()))) as? [String: Any] ?? [:]
    }

    private func asProps() -> OptionsProps {
        var p = OptionsProps()
        p.commands = commands; p.input = input; p.inputExclude = inputExclude
        p.inputChecksumQuick = inputChecksumQuick; p.inputChecksumMin = inputChecksumMin
        p.inputChecksumMax = inputChecksumMax; p.inputChecksumArchives = inputChecksumArchives
        p.dat = dat; p.datExclude = datExclude; p.datNameRegex = datNameRegex
        p.datNameRegexExclude = datNameRegexExclude; p.datDescriptionRegex = datDescriptionRegex
        p.datDescriptionRegexExclude = datDescriptionRegexExclude; p.datCombine = datCombine
        p.datIgnoreParentClone = datIgnoreParentClone; p.patch = patch; p.patchExclude = patchExclude
        p.patchOnly = patchOnly; p.output = output; p.dirMirror = dirMirror; p.dirDatMirror = dirDatMirror
        p.dirDatName = dirDatName; p.dirDatDescription = dirDatDescription; p.dirLetter = dirLetter
        p.dirLetterCount = dirLetterCount; p.dirLetterLimit = dirLetterLimit; p.dirLetterGroup = dirLetterGroup
        p.dirGameSubdir = dirGameSubdir; p.outputConsoleTokens = outputConsoleTokens; p.fixExtension = fixExtension
        p.overwrite = overwrite; p.overwriteInvalid = overwriteInvalid; p.writeRetry = writeRetry
        p.moveDeleteDirs = moveDeleteDirs; p.cleanExclude = cleanExclude; p.cleanBackup = cleanBackup
        p.cleanDryRun = cleanDryRun; p.zipFormat = zipFormat; p.zipExclude = zipExclude; p.zipDatName = zipDatName
        p.linkMode = linkMode; p.symlinkRelative = symlinkRelative; p.header = header; p.removeHeaders = removeHeaders
        p.trimmedGlob = trimmedGlob; p.trimScanFiles = trimScanFiles; p.trimScanArchives = trimScanArchives
        p.trimAddPadding = trimAddPadding; p.mergeRoms = mergeRoms; p.mergeDiscs = mergeDiscs
        p.excludeDisks = excludeDisks; p.allowExcessSets = allowExcessSets; p.allowIncompleteSets = allowIncompleteSets
        p.filterRegex = filterRegex; p.filterRegexExclude = filterRegexExclude; p.filterLanguage = filterLanguage
        p.filterRegion = filterRegion; p.filterCategoryRegex = filterCategoryRegex
        p.noBios = noBios; p.onlyBios = onlyBios; p.noDevice = noDevice; p.onlyDevice = onlyDevice
        p.noUnlicensed = noUnlicensed; p.onlyUnlicensed = onlyUnlicensed; p.onlyRetail = onlyRetail
        p.noDebug = noDebug; p.onlyDebug = onlyDebug; p.noDemo = noDemo; p.onlyDemo = onlyDemo
        p.noBeta = noBeta; p.onlyBeta = onlyBeta; p.noSample = noSample; p.onlySample = onlySample
        p.noPrototype = noPrototype; p.onlyPrototype = onlyPrototype; p.noProgram = noProgram; p.onlyProgram = onlyProgram
        p.noAftermarket = noAftermarket; p.onlyAftermarket = onlyAftermarket; p.noHomebrew = noHomebrew
        p.onlyHomebrew = onlyHomebrew; p.noUnverified = noUnverified; p.onlyUnverified = onlyUnverified
        p.noBad = noBad; p.onlyBad = onlyBad; p.single = single; p.preferGameRegex = preferGameRegex
        p.preferRomRegex = preferRomRegex; p.preferVerified = preferVerified; p.preferGood = preferGood
        p.preferLanguage = preferLanguage; p.preferRegion = preferRegion; p.preferRevision = preferRevision
        p.preferRetail = preferRetail; p.preferParent = preferParent; p.preferFiletype = preferFiletype
        p.preferFilenameRegex = preferFilenameRegex; p.playlistMode = playlistMode
        p.playlistExtensions = playlistExtensions; p.dir2datOutput = dir2datOutput; p.fixdatOutput = fixdatOutput
        p.reportOutput = reportOutput; p.datThreads = datThreads; p.readerThreads = readerThreads
        p.writerThreads = writerThreads; p.tempDir = tempDir; p.disableCache = disableCache; p.cachePath = cachePath
        p.verbose = verbose; p.debugLog = debugLog; p.help = help
        return p
    }

    public var description: String {
        (try? String(data: JSONEncoder().encode(asProps()), encoding: .utf8)) ?? "{}"
    }

    // MARK: - Regex helpers

    public static func getRegex(_ pattern: String?) -> [NSRegularExpression]? {
        guard let pattern, !pattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return pattern.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }.compactMap { line in
            if line.hasPrefix("/"), line.hasSuffix("/") || line.contains("/") {
                let trimmed = String(line.dropFirst())
                if let lastSlash = trimmed.lastIndex(of: "/") {
                    let body = String(trimmed[..<lastSlash])
                    let flags = String(trimmed[trimmed.index(after: lastSlash)...])
                    var opts: NSRegularExpression.Options = []
                    if flags.contains("i") { opts.insert(.caseInsensitive) }
                    return try? NSRegularExpression(pattern: body, options: opts)
                }
            }
            return try? NSRegularExpression(pattern: line)
        }
    }

    private static func filterUniqueUpper(_ array: [String]) -> [String] {
        Array(Set(array.map { $0.uppercased() })).sorted()
    }

    // MARK: - Commands

    public func getCommands() -> Set<String> { Set(commands.map { $0.lowercased() }) }
    public func shouldWrite() -> Bool { writeString() != nil }
    public func writeString() -> String? { ["copy", "move", "link"].first { getCommands().contains($0) } }
    public func shouldCopy() -> Bool { getCommands().contains("copy") }
    public func shouldMove() -> Bool { getCommands().contains("move") }
    public func shouldLink() -> Bool { getCommands().contains("link") }
    public func shouldExtract() -> Bool { getCommands().contains("extract") }
    public func shouldExtractRom(_ rom: ROM) -> Bool { !(rom is Disk) && shouldExtract() }
    public func shouldZip() -> Bool { getCommands().contains("zip") }
    public func shouldZipRom(_ rom: ROM) -> Bool {
        guard !(rom is Disk), shouldZip() else { return false }
        let exclude = getZipExclude()
        guard !exclude.isEmpty else { return true }
        return !GlobScanner.isMatch(rom.getName().replacingOccurrences(of: "^.[\\\\/]", with: "", options: .regularExpression), exclude)
    }
    public func shouldPlaylist() -> Bool { getCommands().contains("playlist") }
    public func shouldDir2Dat() -> Bool { getCommands().contains("dir2dat") }
    public func shouldFixdat() -> Bool { getCommands().contains("fixdat") }
    public func shouldTest() -> Bool { getCommands().contains("test") }
    public func shouldClean() -> Bool { getCommands().contains("clean") }
    public func shouldReport() -> Bool { getCommands().contains("report") }

    // MARK: - Scanning (delegates to GlobScanner)

    public func scanInputFilesWithoutExclusions(walkCallback: FsWalkCallback? = nil) async throws -> [String] {
        try await GlobScanner.scanPathsWithoutExclusions(
            include: input, exclude: inputExclude, walkMode: .files, walkCallback: walkCallback,
            shouldRequireIncludeFiles: shouldWrite() || !(shouldReport() || shouldFixdat())
        )
    }

    public func scanInputSubdirectories(walkCallback: FsWalkCallback? = nil) async throws -> [String] {
        try await GlobScanner.scanPaths(input, walkMode: .directories, walkCallback: walkCallback, shouldRequireFiles: false)
    }

    public static func scanPaths(
        _ globPatterns: [String],
        walkMode: WalkMode,
        walkCallback: FsWalkCallback? = nil,
        shouldRequireFiles: Bool = true
    ) async throws -> [String] {
        try await GlobScanner.scanPaths(globPatterns, walkMode: walkMode, walkCallback: walkCallback, shouldRequireFiles: shouldRequireFiles)
    }

    public func scanDatFilesWithoutExclusions(walkCallback: FsWalkCallback? = nil) async throws -> [String] {
        try await GlobScanner.scanPathsWithoutExclusions(include: dat, exclude: datExclude, walkMode: .files, walkCallback: walkCallback)
    }

    public func scanPatchFilesWithoutExclusions(walkCallback: FsWalkCallback? = nil) async throws -> [String] {
        try await GlobScanner.scanPathsWithoutExclusions(include: patch, exclude: patchExclude, walkMode: .files, walkCallback: walkCallback)
    }

    public func scanOutputFilesWithoutCleanExclusions(
        outputDirs: [String],
        writtenFiles: [File],
        walkCallback: FsWalkCallback? = nil
    ) async throws -> [String] {
        let written = Set(writtenFiles.map { $0.getFilePath() })
        let excluded = Set(try await Self.scanPaths(cleanExclude, walkMode: .files, shouldRequireFiles: false))
        return try await Self.scanPaths(outputDirs, walkMode: .files, walkCallback: walkCallback, shouldRequireFiles: false)
            .filter { !written.contains($0) && (excluded.isEmpty || !excluded.contains($0)) }
            .sorted()
    }

    // MARK: - Getters

    public func getInputPaths() -> [String] { input }
    public func getInputChecksumQuick() -> Bool { inputChecksumQuick }
    public func getInputChecksumMin() -> ChecksumBitmask? { ChecksumBitmaskName.from(name: inputChecksumMin ?? "") }
    public func getInputChecksumMax() -> ChecksumBitmask? { ChecksumBitmaskName.from(name: inputChecksumMax ?? "") }
    public func getInputChecksumArchives() -> InputChecksumArchivesMode? { InputChecksumArchivesMode.from(string: inputChecksumArchives) }
    public func usingDats() -> Bool { !dat.isEmpty }
    public func getDatPaths() -> [String] { dat }
    public func getDatNameRegex() -> [NSRegularExpression]? { Self.getRegex(datNameRegex) }
    public func getDatNameRegexExclude() -> [NSRegularExpression]? { Self.getRegex(datNameRegexExclude) }
    public func getDatDescriptionRegex() -> [NSRegularExpression]? { Self.getRegex(datDescriptionRegex) }
    public func getDatDescriptionRegexExclude() -> [NSRegularExpression]? { Self.getRegex(datDescriptionRegexExclude) }
    public func getDatCombine() -> Bool { datCombine }
    public func getDatIgnoreParentClone() -> Bool { datIgnoreParentClone }
    public func getPatchFileCount() -> Int { patch.count }
    public func getPatchOnly() -> Bool { patchOnly }
    public func getOutput() -> String { output ?? (shouldWrite() ? "" : getTempDir()) }

    public func getOutputDirRoot() -> String {
        let resolved = (getOutput() as NSString).standardizingPath
        let parts = resolved.split(separator: "/").map(String.init)
        for (i, part) in parts.enumerated() where part.range(of: #"\{[a-zA-Z]+\}"#, options: .regularExpression) != nil {
            return parts.prefix(i).joined(separator: "/")
        }
        return resolved
    }

    public func getDirMirror() -> Bool { dirMirror }
    public func getDirDatMirror() -> Bool { dirDatMirror }
    public func getDirDatName() -> Bool { dirDatName }
    public func getDirDatDescription() -> Bool { dirDatDescription }
    public func getDirLetter() -> Bool { dirLetter }
    public func getDirLetterCount() -> Int { dirLetterCount }
    public func getDirLetterLimit() -> Int { dirLetterLimit }
    public func getDirLetterGroup() -> Bool { dirLetterGroup }
    public func getDirGameSubdir() -> GameSubdirMode? { GameSubdirMode.from(string: dirGameSubdir) }
    public func getOutputConsoleTokens() -> String? { outputConsoleTokens }
    public func getFixExtension() -> FixExtensionMode? { FixExtensionMode.from(string: fixExtension) }
    public func getOverwrite() -> Bool { overwrite }
    public func getOverwriteInvalid() -> Bool { overwriteInvalid }
    public func getWriteRetry() -> Int { writeRetry }
    public func getMoveDeleteDirs() -> MoveDeleteDirsMode? { MoveDeleteDirsMode.from(string: moveDeleteDirs) }
    public func getCleanBackup() -> String? { cleanBackup }
    public func getCleanDryRun() -> Bool { cleanDryRun }
    public func getZipFormat() -> ZipFormat? { ZipFormat.from(string: zipFormat) }
    private func getZipExclude() -> String { zipExclude }
    public func getZipDatName() -> Bool { zipDatName }
    public func getLinkMode() -> LinkMode? { LinkMode.from(string: linkMode) }
    public func getSymlinkRelative() -> Bool { symlinkRelative }

    public func shouldReadFileForHeader(_ filePath: String) -> Bool {
        guard let header, !header.isEmpty else { return false }
        return GlobScanner.isMatch(filePath.replacingOccurrences(of: "^.[\\\\/]", with: "", options: .regularExpression), header)
    }

    public func shouldReadFileForTrimming(_ filePath: String) -> Bool {
        guard let trimmedGlob, !trimmedGlob.isEmpty else { return false }
        return GlobScanner.isMatch(filePath.replacingOccurrences(of: "^.[\\\\/]", with: "", options: .regularExpression), trimmedGlob)
    }

    public func getTrimScanFiles() -> TrimScanFilesMode? { TrimScanFilesMode.from(string: trimScanFiles) }
    public func getTrimScanArchives() -> Bool { trimScanArchives }
    public func getTrimAddPadding() -> Bool { trimAddPadding }

    public func canRemoveHeader(_ extension: String) -> Bool {
        guard let removeHeaders else { return false }
        if removeHeaders.count == 1, removeHeaders[0].isEmpty { return true }
        return removeHeaders.contains { $0.lowercased() == `extension`.lowercased() }
    }

    public func getMergeRoms() -> MergeMode? { MergeMode.from(string: mergeRoms) }
    public func getMergeDiscs() -> Bool { mergeDiscs }
    public func getExcludeDisks() -> Bool { excludeDisks }
    public func getAllowExcessSets() -> Bool { allowExcessSets }
    public func getAllowIncompleteSets() -> Bool { allowIncompleteSets }
    public func getFilterRegex() -> [NSRegularExpression]? { Self.getRegex(filterRegex) }
    public func getFilterRegexExclude() -> [NSRegularExpression]? { Self.getRegex(filterRegexExclude) }
    public func getFilterLanguage() -> Set<String> { filterLanguage.isEmpty ? [] : Set(Self.filterUniqueUpper(filterLanguage)) }
    public func getFilterRegion() -> Set<String> { filterRegion.isEmpty ? [] : Set(Self.filterUniqueUpper(filterRegion)) }
    public func getFilterCategoryRegex() -> [NSRegularExpression]? { Self.getRegex(filterCategoryRegex) }
    public func getNoBios() -> Bool { noBios }
    public func getOnlyBios() -> Bool { onlyBios }
    public func getNoDevice() -> Bool { noDevice }
    public func getOnlyDevice() -> Bool { onlyDevice }
    public func getNoUnlicensed() -> Bool { noUnlicensed }
    public func getOnlyUnlicensed() -> Bool { onlyUnlicensed }
    public func getOnlyRetail() -> Bool { onlyRetail }
    public func getNoDebug() -> Bool { noDebug }
    public func getOnlyDebug() -> Bool { onlyDebug }
    public func getNoDemo() -> Bool { noDemo }
    public func getOnlyDemo() -> Bool { onlyDemo }
    public func getNoBeta() -> Bool { noBeta }
    public func getOnlyBeta() -> Bool { onlyBeta }
    public func getNoSample() -> Bool { noSample }
    public func getOnlySample() -> Bool { onlySample }
    public func getNoPrototype() -> Bool { noPrototype }
    public func getOnlyPrototype() -> Bool { onlyPrototype }
    public func getNoProgram() -> Bool { noProgram }
    public func getOnlyProgram() -> Bool { onlyProgram }
    public func getNoAftermarket() -> Bool { noAftermarket }
    public func getOnlyAftermarket() -> Bool { onlyAftermarket }
    public func getNoHomebrew() -> Bool { noHomebrew }
    public func getOnlyHomebrew() -> Bool { onlyHomebrew }
    public func getNoUnverified() -> Bool { noUnverified }
    public func getOnlyUnverified() -> Bool { onlyUnverified }
    public func getNoBad() -> Bool { noBad }
    public func getOnlyBad() -> Bool { onlyBad }
    public func getSingle() -> Bool { single }
    public func getPreferGameRegex() -> [NSRegularExpression]? { Self.getRegex(preferGameRegex) }
    public func getPreferRomRegex() -> [NSRegularExpression]? { Self.getRegex(preferRomRegex) }
    public func getPreferVerified() -> Bool { preferVerified }
    public func getPreferGood() -> Bool { preferGood }
    public func getPreferLanguages() -> [String] { Self.filterUniqueUpper(preferLanguage) }
    public func getPreferRegions() -> [String] { Self.filterUniqueUpper(preferRegion) }
    public func getPreferRevision() -> PreferRevision? { PreferRevision.from(string: preferRevision) }
    public func getPreferRetail() -> Bool { preferRetail }
    public func getPreferParent() -> Bool { preferParent }
    public func getPreferFiletype() -> PreferFiletype? { PreferFiletype.from(string: preferFiletype) }
    public func getPreferFilenameRegex() -> [NSRegularExpression]? { Self.getRegex(preferFilenameRegex) }
    public func getPlaylistMode() -> PlaylistMode? { PlaylistMode.from(string: playlistMode) }
    public func getPlaylistExtensions() -> [String] { playlistExtensions }
    public func getDir2DatOutput() -> String {
        FsUtil.makeLegal(dir2datOutput ?? (shouldWrite() ? getOutputDirRoot() : FileManager.default.currentDirectoryPath))
    }
    public func getFixdatOutput() -> String {
        FsUtil.makeLegal(fixdatOutput ?? (shouldWrite() ? getOutputDirRoot() : FileManager.default.currentDirectoryPath))
    }
    public func getReportOutput() -> String {
        Self.replaceDateTokens(in: reportOutput)
    }
    public func getDatThreads() -> Int { datThreads }
    public func getReaderThreads() -> Int { readerThreads }
    public func getWriterThreads() -> Int { writerThreads }
    public func getTempDir() -> String { tempDir }
    public func getDisableCache() -> Bool { disableCache }
    public func getCachePath() -> String? { cachePath }

    public func getLogLevel() -> LogLevel {
        switch verbose {
        case 1: .info
        case 2: .debug
        case 3...: .trace
        default: .warn
        }
    }

    public func getDebugLog() -> String? {
        guard var debugLog else { return nil }
        if debugLog.isEmpty { debugLog = "igir_%YYYY-%MM-%DDT%HH:%mm:%ss.log" }
        return FsUtil.makeLegal(Self.replaceDateTokens(in: debugLog))
    }

    public func getHelp() -> Bool { help }

    private static func replaceDateTokens(in value: String) -> String {
        var result = value
        let pattern = try? NSRegularExpression(pattern: "%([a-zA-Z])(\\1|o)*")
        let range = NSRange(result.startIndex..., in: result)
        guard let matches = pattern?.matches(in: result, range: range) else { return result }
        let now = Date()
        var seen = Set<String>()
        for match in matches {
            guard let r = Range(match.range, in: result) else { continue }
            let token = String(result[r])
            guard seen.insert(token).inserted else { continue }
            let fmt = token.replacingOccurrences(of: "^%", with: "", options: .regularExpression)
            result = result.replacingOccurrences(of: token, with: DateUtil.format(fmt, date: now))
        }
        return result
    }
}

extension Options: CustomStringConvertible {}
