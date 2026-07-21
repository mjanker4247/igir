import Foundation
import Igir

/// CLI entry point mirroring index.ts behavior.
@main
enum Main {
    static func main() async {
        Logger.shared.setLogLevel(.warn)
        Logger.shared.printHeader()

        let argv = Array(CommandLine.arguments.dropFirst())

        let options: Options
        do {
            options = try ArgumentsParser().parse(argv: argv)

            Logger.shared.setLogLevel(options.getLogLevel())
            if let debugLog = options.getDebugLog() {
                Logger.shared.notice("Writing debug log to: \(debugLog)")
                Logger.shared.openLogFile(debugLog)
            }

            let argvString = argv.map { arg in
                arg.contains(" ") ? "\"\(arg.replacingOccurrences(of: "\"", with: "\\\""))\"" : arg
            }.joined(separator: " ")
            Logger.shared.trace("Parsing CLI arguments: \(argvString)")
            Logger.shared.trace("Parsed CLI options: \(options)")

            if options.getHelp() {
                exit(0)
            }
        } catch let error as IgirException where error.message == "help requested" {
            exit(0)
        } catch {
            Logger.shared.error("\(error)")
            Logger.shared.newLine()
            exit(1)
        }

        if let debugLog = options.getDebugLog() {
            Logger.shared.trace("process: \(ProcessInfo.processInfo.operatingSystemVersionString)")
            Logger.shared.trace("process.executablePath: \(CommandLine.arguments.first ?? "")")
            Logger.shared.trace("package: \(PackageInfo.name) v\(PackageInfo.version)")
            Logger.shared.trace("debugLog: \(debugLog)")
        }

        do {
            EndOfLifeChecker().check()
            await UpdateChecker().check()

            try await Igir(options: options).main()
            await MultiBar.shared.stop()
        } catch let error as IgirException {
            await multiBarStopAndNewline()
            Logger.shared.error("\(error)")
            exit(1)
        } catch {
            await multiBarStopAndNewline()
            Logger.shared.error("\(error)")
            exit(1)
        }
    }

    private static func multiBarStopAndNewline() async {
        let needed = await MultiBar.shared.isActive
        await MultiBar.shared.stop()
        if needed {
            Logger.shared.newLine()
        }
    }
}
