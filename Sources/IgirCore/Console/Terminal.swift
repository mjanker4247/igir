import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A single leading space rendered before every live-region line.
public let liveRegionPadding = " "

/// Protocol for output streams used by Terminal.
public protocol TerminalOutputStream: AnyObject, Sendable {
    var isInteractive: Bool { get }
    var columns: Int { get }
    var rows: Int { get }
    func write(_ string: String)
    func moveCursor(dx: Int, dy: Int)
    func cursorTo(column: Int)
    func clearScreenDown()
    func clearLine(direction: Int)
}

/// FileHandle-backed TTY output stream.
public final class FileHandleTerminalStream: TerminalOutputStream, @unchecked Sendable {
    private let handle: FileHandle
    public let isInteractive: Bool
    public private(set) var columns: Int
    public private(set) var rows: Int

    public init(_ handle: FileHandle = .standardOutput) {
        self.handle = handle
        self.isInteractive = isatty(handle.fileDescriptor) != 0
        let size = Self.readWindowSize(for: handle.fileDescriptor)
        self.columns = size.columns
        self.rows = size.rows
    }

    public func write(_ string: String) {
        if let data = string.data(using: .utf8) {
            try? handle.write(contentsOf: data)
        }
    }

    public func moveCursor(dx: Int, dy: Int) {
        if dy < 0 { write("\u{001B}[\(-dy)A") }
        if dy > 0 { write("\u{001B}[\(dy)B") }
        if dx > 0 { write("\u{001B}[\(dx)C") }
        if dx < 0 { write("\u{001B}[\(-dx)D") }
    }

    public func cursorTo(column: Int) {
        write("\u{001B}[\(column + 1)G")
    }

    public func clearScreenDown() {
        write("\u{001B}[J")
    }

    public func clearLine(direction: Int) {
        write("\u{001B}[\(direction)K")
    }

    public func refreshSize() {
        let size = Self.readWindowSize(for: handle.fileDescriptor)
        columns = size.columns
        rows = size.rows
    }

    private static func readWindowSize(for fd: Int32) -> (columns: Int, rows: Int) {
        var size = winsize()
        if ioctl(fd, UInt(TIOCGWINSZ), &size) == 0, size.ws_col > 0 {
            return (Int(size.ws_col), Int(size.ws_row))
        }
        return (65_536, 65_536)
    }
}

#if canImport(Glibc)
private let TIOCGWINSZ: UInt = 0x5413
#endif

/// Single owner of the physical output stream and live progress region.
public final class Terminal: @unchecked Sendable {
    public static let paintMaxFps = 5

    private let lock = NSLock()
    private var stream: TerminalOutputStream
    private var liveRegionRaw = ""
    private var lastDisplayed = ""
    private var pendingLogLines: [String] = []
    private var lastWriteEndedBlank = false
    private var cursorHidden = false
    private var lastPaintMs: UInt64 = 0
    private var pendingPaint: IgirTimer?
    private var liveRegionPaintQueued = false

    public init(stream: TerminalOutputStream) {
        self.stream = stream
    }

    public func isInteractive() -> Bool {
        stream.isInteractive
    }

    public func setStream(_ stream: TerminalOutputStream) {
        lock.lock()
        defer { lock.unlock() }
        pendingPaint?.cancel()
        pendingPaint = nil
        flushPendingLogs()
        showCursor()
        lastDisplayed = ""
        lastWriteEndedBlank = false
        self.stream = stream
    }

    public func writeLine(_ text: String) {
        lock.lock()
        defer { lock.unlock() }

        if !stream.isInteractive {
            stream.write("\(text)\n")
            return
        }

        if liveRegionRaw.isEmpty && lastDisplayed.isEmpty {
            stream.write("\(text)\n")
            lastWriteEndedBlank = Self.endsWithBlankLine(text)
            return
        }

        pendingLogLines.append(text)
        schedulePaintLocked()
    }

    public func setLiveRegion(_ raw: String) {
        lock.lock()
        defer { lock.unlock() }

        if raw == liveRegionRaw { return }
        let hasRegionAppeared = liveRegionRaw.isEmpty && !raw.isEmpty
        liveRegionRaw = raw

        guard stream.isInteractive else { return }

        if hasRegionAppeared { hideCursorLocked() }

        pendingPaint?.cancel()
        pendingPaint = nil

        if liveRegionPaintQueued { return }
        liveRegionPaintQueued = true
        Task { @MainActor in
            self.flushQueuedLiveRegionPaint()
        }
    }

    private func flushQueuedLiveRegionPaint() {
        lock.lock()
        liveRegionPaintQueued = false
        paintLocked()
        lock.unlock()
    }

    public func clearLiveRegion() {
        lock.lock()
        defer { lock.unlock() }

        pendingPaint?.cancel()
        pendingPaint = nil
        liveRegionPaintQueued = false
        liveRegionRaw = ""

        if stream.isInteractive && (!lastDisplayed.isEmpty || !pendingLogLines.isEmpty) {
            withSynchronizedUpdateLocked {
                if !lastDisplayed.isEmpty { clearDisplayedLocked() }
                flushPendingLogsLocked()
            }
        }
        showCursorLocked()
    }

    private func schedulePaintLocked() {
        if pendingPaint != nil { return }

        let intervalMs = UInt64(1000 / Self.paintMaxFps)
        let elapsedMs = TimeUtil.hrtimeMillis() &- lastPaintMs
        if elapsedMs >= intervalMs {
            paintLocked()
            return
        }

        pendingPaint = IgirTimer.setTimeout({ [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.pendingPaint = nil
            self.paintLocked()
            self.lock.unlock()
        }, timeoutMillis: intervalMs &- elapsedMs)
    }

    private func paintLocked() {
        guard stream.isInteractive else { return }

        if pendingLogLines.isEmpty {
            let displayed = renderFrameLocked()
            if displayed == lastDisplayed { return }
            withSynchronizedUpdateLocked {
                repaintLocked(oldDisplayed: lastDisplayed, newDisplayed: displayed)
            }
            lastDisplayed = displayed
        } else {
            withSynchronizedUpdateLocked {
                clearDisplayedLocked()
                flushPendingLogsLocked()
                let displayed = renderFrameLocked()
                repaintLocked(oldDisplayed: "", newDisplayed: displayed)
                lastDisplayed = displayed
            }
        }
        lastPaintMs = TimeUtil.hrtimeMillis()
    }

    private func flushPendingLogsLocked() {
        guard !pendingLogLines.isEmpty else { return }
        stream.write("\(pendingLogLines.joined(separator: "\n"))\n")
        lastWriteEndedBlank = Self.endsWithBlankLine(pendingLogLines.last ?? "")
        pendingLogLines = []
    }

    private func flushPendingLogs() {
        lock.lock()
        flushPendingLogsLocked()
        lock.unlock()
    }

    private func renderFrameLocked() -> String {
        if liveRegionRaw.isEmpty { return "" }

        var raw = liveRegionRaw
        if lastWriteEndedBlank && raw.hasPrefix("\n") {
            raw.removeFirst()
        }

        let outputLines = raw.split(separator: "\n", omittingEmptySubsequences: false)
            .prefix(max(stream.rows - 1, 0))
            .map { line -> String in
                let lineString = String(line)
                if lineString.count <= stream.columns - 10 {
                    return "\(liveRegionPadding)\(lineString)"
                }
                let stripped = stripAnsi(lineString)
                let stripChars = stripped.count - stream.columns + 10
                if stripChars <= 0 {
                    return "\(liveRegionPadding)\(lineString)"
                }
                return "\(liveRegionPadding)\(lineString.prefix(lineString.count - stripChars))…"
            }

        return outputLines.isEmpty ? "" : "\(outputLines.joined(separator: "\n"))\n"
    }

    private func clearDisplayedLocked() {
        let rowsToMoveUp = lastDisplayed.split(separator: "\n", omittingEmptySubsequences: false).count - 1
        if rowsToMoveUp > 0 {
            stream.moveCursor(dx: 0, dy: -rowsToMoveUp)
            stream.cursorTo(column: 0)
            stream.clearScreenDown()
        }
        lastDisplayed = ""
    }

    private func repaintLocked(oldDisplayed: String, newDisplayed: String) {
        let lastLines = oldDisplayed.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = newDisplayed.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var firstChangedRow = 0
        while firstChangedRow < lastLines.count - 1
            && firstChangedRow < newLines.count - 1
            && lastLines[firstChangedRow] == newLines[firstChangedRow] {
            firstChangedRow += 1
        }

        let rowsToMoveUp = lastLines.count - 1 - firstChangedRow
        if rowsToMoveUp > 0 {
            stream.moveCursor(dx: 0, dy: -rowsToMoveUp)
            stream.cursorTo(column: 0)
        }

        let newlineCount = newLines.count - 1
        let lastLineCount = lastLines.count - 1

        for i in firstChangedRow..<newlineCount {
            stream.cursorTo(column: 0)
            stream.write(newLines[i])
            stream.clearLine(direction: 1)
            stream.write("\n")
        }

        stream.cursorTo(column: 0)

        let extraOldLines = max(0, lastLineCount - newlineCount)
        for i in 0..<extraOldLines {
            stream.clearLine(direction: 0)
            if i < extraOldLines - 1 {
                stream.moveCursor(dx: 0, dy: 1)
            }
        }
        if extraOldLines > 1 {
            stream.moveCursor(dx: 0, dy: -(extraOldLines - 1))
        }
    }

    private func withSynchronizedUpdateLocked(_ paint: () -> Void) {
        stream.write("\u{001B}[?2026h")
        paint()
        stream.write("\u{001B}[?2026l")
    }

    private static func endsWithBlankLine(_ text: String) -> Bool {
        text.isEmpty || text.hasSuffix("\n")
    }

    private func hideCursorLocked() {
        guard stream.isInteractive, !cursorHidden else { return }
        stream.write("\u{001B}[?25l")
        cursorHidden = true
    }

    private func showCursorLocked() {
        if cursorHidden && stream.isInteractive {
            stream.write("\u{001B}[?25h")
        }
        cursorHidden = false
    }

    private func showCursor() {
        lock.lock()
        showCursorLocked()
        lock.unlock()
    }
}

public let terminal: Terminal = {
    let isTest = ProcessInfo.processInfo.environment["IGIR_TEST"] == "1"
    if isTest {
        return Terminal(stream: NullTerminalStream())
    }
    return Terminal(stream: FileHandleTerminalStream())
}()

private final class NullTerminalStream: TerminalOutputStream, @unchecked Sendable {
    let isInteractive = false
    let columns = 65_536
    let rows = 65_536
    func write(_ string: String) {}
    func moveCursor(dx: Int, dy: Int) {}
    func cursorTo(column: Int) {}
    func clearScreenDown() {}
    func clearLine(direction: Int) {}
}
