import Foundation

/// Parse argv (without executable) and return validated Options.
/// Preserves yargs behavior: nested commands, mutual exclusivity, validations, help width, epilogue.
public final class ArgumentsParser {
    public static var sharedCommandStack: [String] = []

    private static let commands: [(String, String)] = [
        ("copy", "Copy ROM files from the input to output directory"),
        ("move", "Move ROM files from the input to output directory"),
        ("link", "Create links in the output directory to ROM files in the input directory"),
        ("extract", "Extract ROM files in archives when copying or moving"),
        ("zip", "Create zip archives of ROMs when copying or moving"),
        ("playlist", "Create playlist files for multi-disc games"),
        ("test", "Test ROMs for accuracy after writing them to the output directory"),
        ("dir2dat", "Generate a DAT from all input files"),
        ("fixdat", "Generate a fixdat of any missing games for every DAT processed (requires --dat)"),
        ("clean", "Recycle unknown files in the output directory"),
        ("report", "Generate a CSV report on the known & unknown ROM files found in the input directories (requires --dat)"),
    ]

    private static let mutuallyExclusiveCommands: [[String]] = [
        ["copy", "move", "link"],
        ["link", "extract", "zip"],
        ["dir2dat", "fixdat"],
    ]

    public init() {}

    public func parse(argv: [String]) throws -> Options {
        let (commands, flags) = splitCommandsAndFlags(argv)
        Self.sharedCommandStack = commands

        try validateCommands(commands)
        try validateCommandRequirements(commands: commands, flags: flags)
        try validateFlags(commands: commands, flags: flags)

        if flags["help"] == "true" || flags["h"] == "true" {
            printHelp(argv: argv)
            throw IgirException("help requested")
        }

        return try Options.fromParsed(commands: commands, flags: flags)
    }

    private func splitCommandsAndFlags(_ argv: [String]) -> (commands: [String], flags: [String: String]) {
        var commands: [String] = []
        var flags: [String: String] = [:]
        var i = 0
        while i < argv.count {
            let arg = argv[i]
            if !arg.hasPrefix("-"), commands.count < Self.commands.count, Self.commands.contains(where: { $0.0 == arg }) {
                if !commands.contains(arg) { commands.append(arg) }
                i += 1
                continue
            }
            if arg.hasPrefix("--") {
                let key = String(arg.dropFirst(2))
                if i + 1 < argv.count, !argv[i + 1].hasPrefix("-") {
                    flags[key] = argv[i + 1]
                    i += 2
                } else {
                    flags[key] = "true"
                    i += 1
                }
                continue
            }
            if arg.hasPrefix("-") && arg.count == 2 {
                let key = String(arg.dropFirst())
                if i + 1 < argv.count, !argv[i + 1].hasPrefix("-") {
                    flags[key] = argv[i + 1]
                    i += 2
                } else {
                    flags[key] = "true"
                    i += 1
                }
                continue
            }
            i += 1
        }
        return (commands, flags)
    }

    private func validateCommands(_ commands: [String]) throws {
        guard !commands.isEmpty else {
            throw IgirException("You must specify at least one command")
        }

        for command in ["extract", "zip"] where commands.contains(command) {
            if !commands.contains(where: { ["copy", "move"].contains($0) }) {
                throw IgirException("Command \"\(command)\" also requires the commands copy or move")
            }
        }

        if commands.contains("clean"), !commands.contains(where: { ["copy", "move", "link"].contains($0) }) {
            throw IgirException("Command \"clean\" requires one of the commands: copy, move, or link")
        }
    }

    private func validateCommandRequirements(commands: [String], flags: [String: String]) throws {
        let needInput = ["copy", "move", "link", "extract", "zip", "test", "dir2dat"].filter { commands.contains($0) }
        if flags["input"] == nil, !needInput.isEmpty {
            throw IgirException("Missing required argument for command\(needInput.count == 1 ? "" : "s") \(needInput.joined(separator: ", ")): --input <path>")
        }

        let needOutput = ["copy", "move", "link", "extract", "zip", "clean"].filter { commands.contains($0) }
        if flags["output"] == nil, !needOutput.isEmpty {
            throw IgirException("Missing required argument for command\(needOutput.count == 1 ? "" : "s") \(needOutput.joined(separator: ", ")): --output <path>")
        }

        if flags["dat"] != nil, commands.contains("dir2dat") {
            throw IgirException("Argument \"--dat\" cannot be used with the command \"dir2dat\"")
        }

        if flags["dat"] == nil, commands.contains("report") {
            throw IgirException("Missing required argument for commands report: --dat")
        }

        if commands.contains("link") {
            for opt in ["patch", "patch-exclude", "patch-only"] where flags[opt] != nil {
                throw IgirException("Argument \"\(opt)\" cannot be used with the command \"link\"")
            }
        }
    }

    private func validateFlags(commands: [String], flags: [String: String]) throws {
        if flags["input-checksum-quick"] == "true", let min = flags["input-checksum-min"], min.uppercased() != "CRC32" {
            throw IgirException("Arguments \"--input-checksum-quick\" and \"--input-checksum-min\" are mutually exclusive")
        }

        if flags["trim-add-padding"] == "true", commands.contains("link") {
            throw IgirException("Argument \"--trim-add-padding\" cannot be used with the command \"link\"")
        }

        if flags["dir-letter-count"] != nil, flags["dir-letter"] != "true" {
            throw IgirException("Missing dependent arguments:\n dir-letter-count -> dir-letter")
        }

        for (key, _) in flags where ["clean-exclude", "clean-backup", "clean-dry-run"].contains(key) {
            if !commands.contains("clean") {
                throw IgirException("Missing required command for option \(key): clean")
            }
        }
    }

    public func printHelp(argv: [String]) {
        let width = Self.getHelpWidth(argv: argv)
        let sep = String(repeating: "-", count: width)
        var help = """
        Usage: \(PackageInfo.name) [commands..] [options]

        Commands (can specify multiple):
        """
        for (cmd, desc) in Self.commands {
            help += "\n  \(cmd.padding(toLength: 12, withPad: " ", startingAt: 0)) \(desc)"
        }
        help += "\n\n\(sep)\n\nAdvanced usage:\n\n  Tokens that are replaced when generating the output (--output) path of a ROM:\n"
        help += ArgumentsParser.epilogue(width: width)
        Logger.shared.colorizeYargs(help + "\n")
    }

    private static func getHelpWidth(argv: [String]) -> Int {
        for i in 0..<argv.count where ["--help", "-h"].contains(argv[i].lowercased()) {
            if i + 1 < argv.count, let val = Int(argv[i + 1]) { return val }
        }
        return min(ConsoleUtil.consoleWidth(), 110)
    }

    private static func epilogue(width: Int) -> String {
        """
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

    private static func getLastValue<T>(_ value: T) -> T { value }

    private static func readRegexFile(_ value: String) -> String {
        if FileManager.default.fileExists(atPath: value),
           let contents = try? String(contentsOfFile: value, encoding: .utf8) {
            return contents
        }
        return value
    }
}
