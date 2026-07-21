import Foundation
import IgirCore
import Testing

@Suite("Logger")
struct LoggerTests {
    private static func ensureTempRoot() async throws {
        let root = Temp.getTempDir()
        if !(await FsUtil.exists(root)) {
            try await FsUtil.mkdir(root, recursive: true)
        }
    }

    @Test(arguments: LogLevel.allCases)
    func setAndGetLogLevel(logLevel: LogLevel) {
        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .trace)
        logger.setLogLevel(logLevel)
        #expect(logger.getLogLevel() == logLevel)
    }

    @Test
    func childStampsPrefixAtTrace() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .trace)
        logger.child("ChildPrefix").trace("child message")
        let output = stream.output()
        #expect(output.contains("child message"))
        #expect(output.contains("ChildPrefix"))
    }

    @Test
    func openLogFileWritesMessages() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.openLogFile(tempFile)
        logger.info("test message")
        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(contents.contains("test message"))
    }

    @Test
    func openLogFileWritesBelowStreamLevel() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .warn)
        logger.openLogFile(tempFile)
        logger.info("below level message")
        #expect(stream.output().isEmpty)
        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(contents.contains("below level message"))
    }

    @Test
    func openLogFileStripsAnsi() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.openLogFile(tempFile)
        logger.info("ansi test message")
        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(!contents.contains("\u{001B}["))
        #expect(contents.contains("ansi test message"))
    }

    @Test
    func openLogFileSkipsEmptyMessages() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .always)
        logger.openLogFile(tempFile)
        logger.newLine()
        // File may not exist if nothing was written.
        if FsUtil.existsSync(tempFile) {
            let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
            #expect(contents.isEmpty)
        }
    }

    @Test
    func openLogFileIncludesTimestampAndLevel() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.openLogFile(tempFile)
        logger.info("timestamped message")
        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(contents.contains("timestamped message"))
        #expect(contents.contains("INFO:"))
        let timestampRegex = try NSRegularExpression(pattern: #"\[\d{2}:\d{2}:\d{2}\.\d{3}\]"#)
        let range = NSRange(contents.startIndex..., in: contents)
        #expect(timestampRegex.firstMatch(in: contents, range: range) != nil)
    }

    @Test
    func openLogFileSwitchesFiles() async throws {
        try await Self.ensureTempRoot()
        let tempFile1 = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger1"))
        let tempFile2 = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger2"))
        defer {
            Task {
                try? await FsUtil.rm(tempFile1, force: true)
                try? await FsUtil.rm(tempFile2, force: true)
            }
        }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.openLogFile(tempFile1)
        logger.info("first file message")
        logger.openLogFile(tempFile2)
        logger.info("second file message")

        let contents1 = String(data: try FsUtil.readFile(tempFile1), encoding: .utf8) ?? ""
        let contents2 = String(data: try FsUtil.readFile(tempFile2), encoding: .utf8) ?? ""
        #expect(contents1.contains("first file message"))
        #expect(!contents1.contains("second file message"))
        #expect(contents2.contains("second file message"))
        #expect(!contents2.contains("first file message"))
    }

    @Test
    func openLogFileAppends() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger1, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger1.openLogFile(tempFile)
        logger1.info("first message")

        let (logger2, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger2.openLogFile(tempFile)
        logger2.info("second message")

        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(contents.contains("first message"))
        #expect(contents.contains("second message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.always))
    func newLineDoesNotWriteAboveAlways(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.newLine()
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.always))
    func newLineWritesAtOrBelowAlways(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.newLine()
        #expect(stream.output() == "\n")
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.trace))
    func traceDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.trace("trace message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.trace))
    func traceWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.trace("trace message")
        #expect(stream.output().contains("trace message"))
    }

    @Test
    func traceIncludesPrefixInStream() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .trace)
        logger.trace("trace message", prefix: "MyPrefix")
        #expect(stream.output().contains("MyPrefix"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.debug))
    func debugDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.debug("debug message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.debug))
    func debugWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.debug("debug message")
        #expect(stream.output().contains("debug message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.info))
    func infoDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.info("info message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.info))
    func infoWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.info("info message")
        #expect(stream.output().contains("info message"))
    }

    @Test
    func infoDoesNotIncludePrefixAboveTrace() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.info("info message", prefix: "MyPrefix")
        #expect(!stream.output().contains("MyPrefix"))
    }

    @Test
    func infoWritesPrefixToLogFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("logger"))
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }

        let (logger, _) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.openLogFile(tempFile)
        logger.info("prefixed message", prefix: "FilePrefix")
        let contents = String(data: try FsUtil.readFile(tempFile), encoding: .utf8) ?? ""
        #expect(contents.contains("FilePrefix"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.warn))
    func warnDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.warn("warn message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.warn))
    func warnWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.warn("warn message")
        #expect(stream.output().contains("warn message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.error))
    func errorDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.error("error message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.error))
    func errorWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.error("error message")
        #expect(stream.output().contains("error message"))
    }

    @Test
    func printFrozenBarKeepsSnapshotsAdjacent() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .always)
        logger.printFrozenBar(" first bar")
        logger.printFrozenBar("\n second bar")
        let output = stream.output()
        #expect(output.contains("first bar"))
        #expect(output.contains("second bar"))
        #expect(!output.contains("\n\n"))
    }

    @Test
    func printFrozenBarSeparatesFollowingLog() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .info)
        logger.printFrozenBar(" frozen bar")
        logger.info("following message")
        let output = stream.output()
        #expect(output.contains("frozen bar"))
        #expect(output.contains("following message"))
        #expect(output.contains("\n\n"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.always))
    func printHeaderDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.printHeader()
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.always))
    func printHeaderWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.printHeader()
        #expect(!stream.output().isEmpty)
    }
}
