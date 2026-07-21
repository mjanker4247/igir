import Foundation
import IgirCore
import Testing

@Suite("Terminal")
struct TerminalTests {
    @Test
    func isInteractiveFalseForNonTTY() {
        let stream = CapturingTerminalStream(isInteractive: false)
        let terminal = Terminal(stream: stream)
        #expect(!terminal.isInteractive())
    }

    @Test
    func writeLineAppendsTrailingNewline() {
        let stream = CapturingTerminalStream()
        let terminal = Terminal(stream: stream)
        terminal.writeLine("hello")
        #expect(stream.output() == "hello\n")
    }

    @Test
    func writeLineWritesMultipleInOrder() {
        let stream = CapturingTerminalStream()
        let terminal = Terminal(stream: stream)
        terminal.writeLine("a")
        terminal.writeLine("b")
        #expect(stream.output() == "a\nb\n")
    }

    @Test
    func setLiveRegionDoesNotDrawOnNonTTY() {
        let stream = CapturingTerminalStream(isInteractive: false)
        let terminal = Terminal(stream: stream)
        terminal.setLiveRegion("progress bar")
        #expect(stream.output().isEmpty)
    }

    @Test
    func setLiveRegionDoesNotCorruptFollowingLogsOnNonTTY() {
        let stream = CapturingTerminalStream(isInteractive: false)
        let terminal = Terminal(stream: stream)
        terminal.setLiveRegion("progress bar")
        terminal.writeLine("log line")
        #expect(stream.output() == "log line\n")
    }

    @Test
    func clearLiveRegionDoesNotWriteOnNonTTY() {
        let stream = CapturingTerminalStream(isInteractive: false)
        let terminal = Terminal(stream: stream)
        terminal.setLiveRegion("progress bar")
        terminal.clearLiveRegion()
        #expect(stream.output().isEmpty)
    }

    @Test
    func setStreamRedirectsSubsequentOutput() {
        let first = CapturingTerminalStream()
        let second = CapturingTerminalStream()
        let terminal = Terminal(stream: first)

        terminal.setStream(second)
        terminal.writeLine("redirected")

        #expect(second.output() == "redirected\n")
        #expect(first.output().isEmpty)
    }
}
