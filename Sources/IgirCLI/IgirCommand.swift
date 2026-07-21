import ArgumentParser
import Foundation
import IgirCore

/// Stackable top-level commands (e.g. `copy zip clean`), not exclusive subcommands.
enum IgirCommandName: String, CaseIterable, ExpressibleByArgument, Sendable {
    case copy
    case move
    case link
    case extract
    case zip
    case playlist
    case test
    case dir2dat
    case fixdat
    case clean
    case report

    var helpDescription: String {
        switch self {
        case .copy: "Copy ROM files from the input to output directory"
        case .move: "Move ROM files from the input to output directory"
        case .link: "Create links in the output directory to ROM files in the input directory"
        case .extract: "Extract ROM files in archives when copying or moving"
        case .zip: "Create zip archives of ROMs when copying or moving"
        case .playlist: "Create playlist files for multi-disc games"
        case .test: "Test ROMs for accuracy after writing them to the output directory"
        case .dir2dat: "Generate a DAT from all input files"
        case .fixdat: "Generate a fixdat of any missing games for every DAT processed (requires --dat)"
        case .clean: "Recycle unknown files in the output directory"
        case .report: "Generate a CSV report on the known & unknown ROM files found in the input directories (requires --dat)"
        }
    }
}

@main
struct IgirCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: PackageInfo.name,
        abstract: PackageInfo.description,
        discussion: Self.discussionText
    )

    @Argument(help: ArgumentHelp(
        "Commands to run (stackable).",
        discussion: IgirCommandName.allCases.map { "\($0.rawValue) — \($0.helpDescription)" }.joined(separator: "\n")
    ))
    var commands: [IgirCommandName] = []

    // MARK: - ROM input

    @Option(name: [.customShort("i"), .customLong("input")], parsing: .singleValue, help: "Path(s) to ROM files or archives (supports globbing)")
    var input: [String] = []

    @Option(name: [.customShort("I"), .customLong("input-exclude")], parsing: .singleValue, help: "Path(s) to ROM files or archives to exclude from processing (supports globbing)")
    var inputExclude: [String] = []

    @Flag(name: .customLong("input-checksum-quick"), help: "Only read checksums from archive headers, don't decompress to calculate")
    var inputChecksumQuick = false

    @Option(name: .customLong("input-checksum-min"), help: "The minimum checksum level to calculate and use for matching")
    var inputChecksumMin: String?

    @Option(name: .customLong("input-checksum-max"), help: "The maximum checksum level to calculate and use for matching")
    var inputChecksumMax: String?

    @Option(name: .customLong("input-checksum-archives"), help: "Calculate checksums of archive files themselves, allowing them to match files in DATs")
    var inputChecksumArchives: String?

    // MARK: - DAT input

    @Option(name: [.customShort("d"), .customLong("dat")], parsing: .singleValue, help: "Path(s) to DAT files or archives (supports globbing)")
    var dat: [String] = []

    @Option(name: .customLong("dat-exclude"), parsing: .singleValue, help: "Path(s) to DAT files or archives to exclude from processing (supports globbing)")
    var datExclude: [String] = []

    @Option(name: .customLong("dat-name-regex"), parsing: .singleValue, help: "Regular expression of DAT names to process")
    var datNameRegex: [String] = []

    @Option(name: .customLong("dat-name-regex-exclude"), parsing: .singleValue, help: "Regular expression of DAT names to exclude from processing")
    var datNameRegexExclude: [String] = []

    @Option(name: .customLong("dat-description-regex"), parsing: .singleValue, help: "Regular expression of DAT descriptions to process")
    var datDescriptionRegex: [String] = []

    @Option(name: .customLong("dat-description-regex-exclude"), parsing: .singleValue, help: "Regular expression of DAT descriptions to exclude from processing")
    var datDescriptionRegexExclude: [String] = []

    @Flag(name: .customLong("dat-combine"), help: "Combine every game from every found & filtered DAT into one DAT")
    var datCombine = false

    @Flag(name: .customLong("dat-ignore-parent-clone"), help: "Ignore any parent/clone information found in DATs")
    var datIgnoreParentClone = false

    // MARK: - Patch input

    @Option(name: [.customShort("p"), .customLong("patch")], parsing: .singleValue, help: "Path(s) to ROM patch files or archives (supports globbing)")
    var patch: [String] = []

    @Option(name: [.customShort("P"), .customLong("patch-exclude")], parsing: .singleValue, help: "Path(s) to ROM patch files or archives to exclude from processing (supports globbing)")
    var patchExclude: [String] = []

    @Flag(name: .customLong("patch-only"), help: "Only write patched ROMs to the output directory")
    var patchOnly = false

    // MARK: - ROM output path

    @Option(name: [.customShort("o"), .customLong("output")], help: "Path to the ROM output directory (supports replaceable tokens)")
    var output: String?

    @Flag(name: .customLong("dir-mirror"), help: "Use the input subdirectory structure for the output directory")
    var dirMirror = false

    @Flag(name: .customLong("dir-dat-mirror"), help: "Use the DAT subdirectory structure for the output directory")
    var dirDatMirror = false

    @Flag(name: [.customShort("D"), .customLong("dir-dat-name")], help: "Append the DAT name as a subdirectory in the output directory")
    var dirDatName = false

    @Flag(name: .customLong("dir-dat-description"), help: "Append the DAT description as a subdirectory in the output directory")
    var dirDatDescription = false

    @Flag(name: .customLong("dir-letter"), help: "Append the first letter of the game name as a subdirectory")
    var dirLetter = false

    @Option(name: .customLong("dir-letter-count"), help: "How many letters to use for the subdirectory name")
    var dirLetterCount: Int?

    @Option(name: .customLong("dir-letter-limit"), help: "Limit the number of games in letter subdirectories")
    var dirLetterLimit: Int?

    @Flag(name: .customLong("dir-letter-group"), help: "Group letter substrings into the same subdirectory")
    var dirLetterGroup = false

    @Option(name: .customLong("dir-game-subdir"), help: "Append the game name as a subdirectory")
    var dirGameSubdir: String?

    @Option(name: .customLong("output-console-tokens"), help: "Append console-specific tokens as a subdirectory")
    var outputConsoleTokens: String?

    // MARK: - ROM writing

    @Option(name: .customLong("fix-extension"), help: "Correct ROM file extensions")
    var fixExtension: String?

    @Flag(name: [.customShort("O"), .customLong("overwrite")], help: "Overwrite any files in the output directory")
    var overwrite = false

    @Flag(name: .customLong("overwrite-invalid"), help: "Overwrite only files that don't match the expected size or checksums")
    var overwriteInvalid = false

    @Option(name: .customLong("write-retry"), help: "Number of extra retry attempts when writing a file fails")
    var writeRetry: Int?

    @Option(name: .customLong("move-delete-dirs"), help: "Delete empty directories after moving files")
    var moveDeleteDirs: String?

    // MARK: - clean

    @Option(name: [.customShort("C"), .customLong("clean-exclude")], parsing: .singleValue, help: "Path(s) to files to exclude from cleaning (supports globbing)")
    var cleanExclude: [String] = []

    @Option(name: .customLong("clean-backup"), help: "Directory to move cleaned files to instead of recycling")
    var cleanBackup: String?

    @Flag(name: .customLong("clean-dry-run"), help: "Don't clean any files, only log what would be cleaned")
    var cleanDryRun = false

    // MARK: - zip

    @Option(name: .customLong("zip-format"), help: "Zip format to use when writing archives")
    var zipFormat: String?

    @Option(name: [.customShort("Z"), .customLong("zip-exclude")], help: "Glob pattern of ROM filenames to exclude from zipping")
    var zipExclude: String?

    @Flag(name: .customLong("zip-dat-name"), help: "Group ROMs into one zip per DAT")
    var zipDatName = false

    // MARK: - link

    @Option(name: .customLong("link-mode"), help: "Link mode to use (hardlink, symlink, reflink)")
    var linkMode: String?

    @Flag(name: .customLong("symlink-relative"), help: "Create symlinks as relative paths")
    var symlinkRelative = false

    // MARK: - Headers / trimming

    @Option(name: .customLong("header"), help: "Glob pattern of input filenames to force header detection for")
    var header: String?

    @Option(name: [.customShort("H"), .customLong("remove-headers")], help: "Remove known headers from ROMs, optionally limited to comma-separated extensions")
    var removeHeaders: String?

    @Option(name: .customLong("trimmed-glob"), help: "Glob pattern of input filenames to force trimming detection for")
    var trimmedGlob: String?

    @Option(name: .customLong("trim-scan-files"), help: "Detect trimming for uncompressed files")
    var trimScanFiles: String?

    @Flag(name: .customLong("trim-scan-archives"), help: "Detect trimming for files in archives")
    var trimScanArchives = false

    @Flag(name: .customLong("trim-add-padding"), help: "Add padding back to trimmed ROMs")
    var trimAddPadding = false

    // MARK: - ROM set

    @Option(name: .customLong("merge-roms"), help: "ROM merge/split mode (requires DATs)")
    var mergeRoms: String?

    @Flag(name: .customLong("merge-discs"), help: "Merge multi-disc games into one directory")
    var mergeDiscs = false

    @Flag(name: .customLong("exclude-disks"), help: "Exclude CHD/disk files from writing")
    var excludeDisks = false

    @Flag(name: .customLong("allow-excess-sets"), help: "Allow writing excess ROM sets")
    var allowExcessSets = false

    @Flag(name: .customLong("allow-incomplete-sets"), help: "Allow writing games that don't have all of their ROMs")
    var allowIncompleteSets = false

    // MARK: - Filtering

    @Option(name: [.customShort("x"), .customLong("filter-regex")], parsing: .singleValue, help: "Regular expression of game names to filter to")
    var filterRegex: [String] = []

    @Option(name: [.customShort("X"), .customLong("filter-regex-exclude")], parsing: .singleValue, help: "Regular expression of game names to exclude")
    var filterRegexExclude: [String] = []

    @Option(name: [.customShort("L"), .customLong("filter-language")], parsing: .singleValue, help: "List of comma-separated languages to filter to")
    var filterLanguage: [String] = []

    @Option(name: [.customShort("R"), .customLong("filter-region")], parsing: .singleValue, help: "List of comma-separated regions to filter to")
    var filterRegion: [String] = []

    @Option(name: .customLong("filter-category-regex"), parsing: .singleValue, help: "Regular expression of categories to filter to")
    var filterCategoryRegex: [String] = []

    @Flag(name: .customLong("no-bios"), help: "Filter out BIOS files")
    var noBios = false
    @Flag(name: .customLong("only-bios"), help: ArgumentHelp("Filter to only BIOS files", visibility: .hidden))
    var onlyBios = false

    @Flag(name: .customLong("no-device"), help: "Filter out MAME devices")
    var noDevice = false
    @Flag(name: .customLong("only-device"), help: ArgumentHelp("Filter to only MAME devices", visibility: .hidden))
    var onlyDevice = false

    @Flag(name: .customLong("no-unlicensed"), help: "Filter out unlicensed ROMs")
    var noUnlicensed = false
    @Flag(name: .customLong("only-unlicensed"), help: ArgumentHelp("Filter to only unlicensed ROMs", visibility: .hidden))
    var onlyUnlicensed = false

    @Flag(name: .customLong("only-retail"), help: "Filter to only retail releases")
    var onlyRetail = false

    @Flag(name: .customLong("no-debug"), help: "Filter out debug ROMs")
    var noDebug = false
    @Flag(name: .customLong("only-debug"), help: ArgumentHelp("", visibility: .hidden))
    var onlyDebug = false

    @Flag(name: .customLong("no-demo"), help: "Filter out demo ROMs")
    var noDemo = false
    @Flag(name: .customLong("only-demo"), help: ArgumentHelp("", visibility: .hidden))
    var onlyDemo = false

    @Flag(name: .customLong("no-beta"), help: "Filter out beta ROMs")
    var noBeta = false
    @Flag(name: .customLong("only-beta"), help: ArgumentHelp("", visibility: .hidden))
    var onlyBeta = false

    @Flag(name: .customLong("no-sample"), help: "Filter out sample ROMs")
    var noSample = false
    @Flag(name: .customLong("only-sample"), help: ArgumentHelp("", visibility: .hidden))
    var onlySample = false

    @Flag(name: .customLong("no-prototype"), help: "Filter out prototype ROMs")
    var noPrototype = false
    @Flag(name: .customLong("only-prototype"), help: ArgumentHelp("", visibility: .hidden))
    var onlyPrototype = false

    @Flag(name: .customLong("no-program"), help: "Filter out program ROMs")
    var noProgram = false
    @Flag(name: .customLong("only-program"), help: ArgumentHelp("", visibility: .hidden))
    var onlyProgram = false

    @Flag(name: .customLong("no-aftermarket"), help: "Filter out aftermarket ROMs")
    var noAftermarket = false
    @Flag(name: .customLong("only-aftermarket"), help: ArgumentHelp("", visibility: .hidden))
    var onlyAftermarket = false

    @Flag(name: .customLong("no-homebrew"), help: "Filter out homebrew ROMs")
    var noHomebrew = false
    @Flag(name: .customLong("only-homebrew"), help: ArgumentHelp("", visibility: .hidden))
    var onlyHomebrew = false

    @Flag(name: .customLong("no-unverified"), help: "Filter out unverified ROMs")
    var noUnverified = false
    @Flag(name: .customLong("only-unverified"), help: ArgumentHelp("", visibility: .hidden))
    var onlyUnverified = false

    @Flag(name: .customLong("no-bad"), help: "Filter out bad dump ROMs")
    var noBad = false
    @Flag(name: .customLong("only-bad"), help: ArgumentHelp("", visibility: .hidden))
    var onlyBad = false

    // MARK: - 1G1R preferences

    @Flag(name: [.customShort("s"), .customLong("single")], help: "Output only one ROM per game (1G1R)")
    var single = false

    @Option(name: .customLong("prefer-game-regex"), parsing: .singleValue, help: "Regular expression of preferred game names")
    var preferGameRegex: [String] = []

    @Option(name: .customLong("prefer-rom-regex"), parsing: .singleValue, help: "Regular expression of preferred ROM names")
    var preferRomRegex: [String] = []

    @Flag(name: .customLong("prefer-verified"), help: "Prefer verified ROMs")
    var preferVerified = false

    @Flag(name: .customLong("prefer-good"), help: "Prefer good dump ROMs")
    var preferGood = false

    @Option(name: [.customShort("l"), .customLong("prefer-language")], parsing: .singleValue, help: "List of comma-separated preferred languages")
    var preferLanguage: [String] = []

    @Option(name: [.customShort("r"), .customLong("prefer-region")], parsing: .singleValue, help: "List of comma-separated preferred regions")
    var preferRegion: [String] = []

    @Option(name: .customLong("prefer-revision"), help: "Preferred revision preference")
    var preferRevision: String?

    @Flag(name: .customLong("prefer-retail"), help: "Prefer retail ROMs")
    var preferRetail = false

    @Flag(name: .customLong("prefer-parent"), help: "Prefer parent ROMs over clones")
    var preferParent = false

    @Option(name: .customLong("prefer-filetype"), help: "Preferred input filetype")
    var preferFiletype: String?

    @Option(name: .customLong("prefer-filename-regex"), parsing: .singleValue, help: "Regular expression of preferred filenames")
    var preferFilenameRegex: [String] = []

    // MARK: - playlist / dir2dat / fixdat / report

    @Option(name: .customLong("playlist-mode"), help: "Playlist generation mode")
    var playlistMode: String?

    @Option(name: .customLong("playlist-extensions"), parsing: .singleValue, help: "File extensions to include in playlists")
    var playlistExtensions: [String] = []

    @Option(name: .customLong("dir2dat-output"), help: "dir2dat output directory or file")
    var dir2datOutput: String?

    @Option(name: .customLong("fixdat-output"), help: "fixdat output directory or file")
    var fixdatOutput: String?

    @Option(name: .customLong("report-output"), help: "Report output file location (supports date/time tokens)")
    var reportOutput: String?

    // MARK: - Concurrency / cache / debug

    @Option(name: .customLong("dat-threads"), help: "Number of DATs to process in parallel")
    var datThreads: Int?

    @Option(name: .customLong("reader-threads"), help: "Maximum number of ROMs to read in parallel per disk")
    var readerThreads: Int?

    @Option(name: .customLong("writer-threads"), help: "Maximum number of ROMs to write in parallel")
    var writerThreads: Int?

    @Option(name: .customLong("temp-dir"), help: "Path to a directory for temporary files")
    var tempDir: String?

    @Flag(name: .customLong("disable-cache"), help: "Disable loading or saving the cache file")
    var disableCache = false

    @Option(name: .customLong("cache-path"), help: "Location for the cache file")
    var cachePath: String?

    @Flag(name: [.customShort("v"), .customLong("verbose")], help: "Enable verbose logging, can specify up to three times (-vvv)")
    var verbose = false

    @Option(name: .customLong("debug-log"), help: "Generate a debug log file to attach to bug reports")
    var debugLog: String?

    // MARK: - Validation

    mutating func validate() throws {
        let names = uniqueCommandNames()
        guard !names.isEmpty else {
            throw ValidationError("You must specify at least one command")
        }

        try validateMutualExclusivity(names)
        try validateCommandDependencies(names)
        try validateCommandRequirements(names)
        try validateFlags(names)
    }

    // MARK: - Run

    func run() async throws {
        logger.setLogLevel(.warn)
        logger.printHeader()

        // Options / Igir orchestration still live in excluded Models/Modules sources.
        logger.warn("ROM processing is not available yet in this Swift build (core modules excluded).")
        logger.trace("commands: \(uniqueCommandNames().map(\.rawValue).joined(separator: ","))")
        logger.trace("input: \(input)")
        logger.trace("dat: \(dat)")
        logger.trace("output: \(output as Any)")
    }

    // MARK: - Validation helpers

    private func uniqueCommandNames() -> [IgirCommandName] {
        var seen = Set<IgirCommandName>()
        var result: [IgirCommandName] = []
        for command in commands where seen.insert(command).inserted {
            result.append(command)
        }
        return result
    }

    private func validateMutualExclusivity(_ names: [IgirCommandName]) throws {
        let set = Set(names)
        let groups: [[IgirCommandName]] = [
            [.copy, .move, .link],
            [.link, .extract, .zip],
            [.dir2dat, .fixdat],
        ]
        for group in groups {
            let overlap = group.filter { set.contains($0) }
            if overlap.count > 1 {
                throw ValidationError(
                    "Commands \(overlap.map(\.rawValue).joined(separator: ", ")) are mutually exclusive"
                )
            }
        }
    }

    private func validateCommandDependencies(_ names: [IgirCommandName]) throws {
        let set = Set(names)
        for command in [IgirCommandName.extract, .zip] where set.contains(command) {
            if !set.contains(.copy) && !set.contains(.move) {
                throw ValidationError("Command \"\(command.rawValue)\" also requires the commands copy or move")
            }
        }
        if set.contains(.clean), !set.contains(.copy), !set.contains(.move), !set.contains(.link) {
            throw ValidationError("Command \"clean\" requires one of the commands: copy, move, or link")
        }
    }

    private func validateCommandRequirements(_ names: [IgirCommandName]) throws {
        let set = Set(names)
        let needInput: [IgirCommandName] = [.copy, .move, .link, .extract, .zip, .test, .dir2dat]
            .filter { set.contains($0) }
        if input.isEmpty, !needInput.isEmpty {
            let label = needInput.count == 1 ? "command" : "commands"
            throw ValidationError(
                "Missing required argument for \(label) \(needInput.map(\.rawValue).joined(separator: ", ")): --input <path>"
            )
        }

        let needOutput: [IgirCommandName] = [.copy, .move, .link, .extract, .zip, .clean]
            .filter { set.contains($0) }
        if output == nil, !needOutput.isEmpty {
            let label = needOutput.count == 1 ? "command" : "commands"
            throw ValidationError(
                "Missing required argument for \(label) \(needOutput.map(\.rawValue).joined(separator: ", ")): --output <path>"
            )
        }

        if !dat.isEmpty, set.contains(.dir2dat) {
            throw ValidationError("Argument \"--dat\" cannot be used with the command \"dir2dat\"")
        }

        if dat.isEmpty, set.contains(.report) {
            throw ValidationError("Missing required argument for commands report: --dat")
        }

        if set.contains(.link) {
            let patchOpts: [(Bool, String)] = [
                (!patch.isEmpty, "--patch"),
                (!patchExclude.isEmpty, "--patch-exclude"),
                (patchOnly, "--patch-only"),
            ]
            for (present, name) in patchOpts where present {
                throw ValidationError("Argument \"\(name)\" cannot be used with the command \"link\"")
            }
        }
    }

    private func validateFlags(_ names: [IgirCommandName]) throws {
        let set = Set(names)

        if inputChecksumQuick, let min = inputChecksumMin, min.uppercased() != "CRC32" {
            throw ValidationError(
                "Arguments \"--input-checksum-quick\" and \"--input-checksum-min\" are mutually exclusive"
            )
        }

        if trimAddPadding, set.contains(.link) {
            throw ValidationError("Argument \"--trim-add-padding\" cannot be used with the command \"link\"")
        }

        if dirLetterCount != nil, !dirLetter {
            throw ValidationError("Missing dependent arguments:\n dir-letter-count -> dir-letter")
        }

        let cleanOnly: [(Bool, String)] = [
            (!cleanExclude.isEmpty, "clean-exclude"),
            (cleanBackup != nil, "clean-backup"),
            (cleanDryRun, "clean-dry-run"),
        ]
        for (present, key) in cleanOnly where present && !set.contains(.clean) {
            throw ValidationError("Missing required command for option \(key): clean")
        }

        if noBios && onlyBios {
            throw ValidationError("Arguments \"--no-bios\" and \"--only-bios\" are mutually exclusive")
        }
        if noDevice && onlyDevice {
            throw ValidationError("Arguments \"--no-device\" and \"--only-device\" are mutually exclusive")
        }
        if noUnlicensed && onlyUnlicensed {
            throw ValidationError("Arguments \"--no-unlicensed\" and \"--only-unlicensed\" are mutually exclusive")
        }
        if disableCache && cachePath != nil {
            throw ValidationError("Arguments \"--disable-cache\" and \"--cache-path\" are mutually exclusive")
        }
    }

    // MARK: - Helpers

    private static func readRegexValues(_ values: [String]) -> String? {
        guard !values.isEmpty else { return nil }
        return values.map { value in
            if FileManager.default.fileExists(atPath: value),
               let contents = try? String(contentsOfFile: value, encoding: .utf8) {
                return contents
            }
            return value
        }.joined(separator: "\n")
    }

    private static func splitCommaValues(_ values: [String]) -> [String] {
        values.flatMap { value in
            value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        }.filter { !$0.isEmpty }
    }

    private static func parseRemoveHeaders(_ value: String?) -> [String]? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return [""]
        }
        return trimmed.split(separator: ",").map { part in
            let ext = part.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"^\.+"#, with: "", options: .regularExpression)
            return ".\(ext)"
        }
    }

    private static let discussionText = """
    Commands are stackable (e.g. copy zip clean), not exclusive subcommands.

    Tokens that are replaced when generating the output (--output) path of a ROM:
      {datName}, {datDescription}, {region}, {language}, {type}, {category}, {genre}
      {inputDirname}, {outputBasename}, {outputName}, {outputExt}
      {adam}, {batocera}, {crossmix}, {es}, {funkeyos}, {minui}, {mister}, {miyoocfw}, {onion}, {pocket}, {retrodeck}, {rocknix}, {romm}, {spruce}, {twmenu}

    Example use cases:

      Merge ROMs into an existing ROM collection and delete any unrecognized files:
        \(PackageInfo.name) copy clean --dat "*.dat" --input New-ROMs --input ROMs --output ROMs

      Organize and zip an existing ROM collection:
        \(PackageInfo.name) move zip --dat "*.dat" --input ROMs --output ROMs

      Generate a report on an existing ROM collection, without copying or moving ROMs (read only):
        \(PackageInfo.name) report --dat "*.dat" --input ROMs
    """
}

private extension Array where Element == String {
    var nilIfEmpty: [String]? { isEmpty ? nil : self }
}
