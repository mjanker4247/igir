import Foundation
import IgirCore
import Testing

@Suite("PrefixedLogger")
struct PrefixedLoggerTests {
    @Test(arguments: LoggerTestHelpers.levelsAbove(.trace))
    func traceDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").trace("trace message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.trace))
    func traceWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").trace("trace message")
        #expect(stream.output().contains("trace message"))
    }

    @Test
    func traceIncludesPrefixAtTraceLevel() {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: .trace)
        logger.child("MyPrefix").trace("trace message")
        #expect(stream.output().contains("MyPrefix"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.debug))
    func debugDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").debug("debug message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.debug))
    func debugWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").debug("debug message")
        #expect(stream.output().contains("debug message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.info))
    func infoDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").info("info message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.info))
    func infoWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").info("info message")
        #expect(stream.output().contains("info message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.warn))
    func warnDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").warn("warn message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.warn))
    func warnWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").warn("warn message")
        #expect(stream.output().contains("warn message"))
    }

    @Test(arguments: LoggerTestHelpers.levelsAbove(.error))
    func errorDoesNotWriteAbove(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").error("error message")
        #expect(stream.output().isEmpty)
    }

    @Test(arguments: LoggerTestHelpers.levelsAtOrBelow(.error))
    func errorWritesAtOrBelow(logLevel: LogLevel) {
        let (logger, stream) = LoggerTestHelpers.makeLogger(logLevel: logLevel)
        logger.child("MyPrefix").error("error message")
        #expect(stream.output().contains("error message"))
    }
}
