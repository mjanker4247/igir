import Foundation

/// Wrapper for multiple SingleBars; should be treated as a singleton per instance.
public final class MultiBar: @unchecked Sendable {
    private static let renderMinFps = 5
    private static let lock = NSLock()
    private static var multiBars: [MultiBar] = []
    private static var exitHandlersRegistered = false

    private let lock = NSLock()
    private var singleBars: [SingleBar] = []
    private var renderTimer: IgirTimer?
    private var stopped = false

    private init() {}

    public static func create() -> MultiBar {
        lock.lock()
        defer { lock.unlock() }

        if !exitHandlersRegistered {
            atexit { MultiBar.stop() }
            exitHandlersRegistered = true
        }

        let multiBar = MultiBar()
        multiBars.append(multiBar)
        return multiBar
    }

    public static func isActive() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !multiBars.isEmpty
    }

    public static func stop() {
        lock.lock()
        defer { lock.unlock() }
        while !multiBars.isEmpty {
            multiBars.removeFirst().stop()
        }
    }

    public func addSingleBar(options: SingleBarOptions = SingleBarOptions(), parentSingleBar: SingleBar? = nil) -> SingleBar {
        lock.lock()
        defer { lock.unlock() }

        let singleBar = SingleBar(multiBar: self, options: options)

        if let parentSingleBar,
           let parentIndex = singleBars.firstIndex(where: { $0 === parentSingleBar }) {
            let insertionIndex = singleBars[(parentIndex + 1)...].firstIndex { $0.getIndentSize() == 0 }
            if let insertionIndex {
                singleBars.insert(singleBar, at: insertionIndex)
            } else {
                singleBars.append(singleBar)
            }
        } else {
            singleBars.append(singleBar)
        }

        if singleBar.getIndentSize() == 0 {
            clearAndRenderLocked()
        }

        return singleBar
    }

    public func freezeSingleBar(_ singleBar: SingleBar) {
        lock.lock()
        defer { lock.unlock() }

        guard let idx = singleBars.firstIndex(where: { $0 === singleBar }) else { return }

        _ = singleBar.format()
        let lastOutput = singleBar.lastOutput
        singleBars.remove(at: idx)

        if let lastOutput {
            let prefix = singleBar.getIndentSize() == 0 ? "\n" : ""
            logger.printFrozenBar("\(prefix)\(liveRegionPadding)\(lastOutput)")
        }

        clearAndRenderLocked()
    }

    public func removeSingleBar(_ singleBar: SingleBar) {
        lock.lock()
        defer { lock.unlock() }
        singleBars.removeAll { $0 === singleBar }
    }

    public func clearAndRender() {
        lock.lock()
        defer { lock.unlock() }
        clearAndRenderLocked()
    }

    private func clearAndRenderLocked() {
        if stopped { return }

        renderTimer?.cancel()
        if terminal.isInteractive() {
            renderTimer = IgirTimer.setTimeout({ [weak self] in
                self?.clearAndRender()
            }, timeoutMillis: max(UInt64(1000 / Self.renderMinFps), 1))
        }

        let rawOutput = singleBars
            .flatMap { singleBar -> [String] in
                let lines = singleBar.format().split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
                if singleBar.getIndentSize() == 0 {
                    return [""] + lines
                }
                return lines
            }
            .joined(separator: "\n")

        terminal.setLiveRegion(rawOutput)
    }

    private func stop() {
        lock.lock()
        defer { lock.unlock() }

        if stopped { return }

        clearAndRenderLocked()

        let copy = singleBars
        for progressBar in copy {
            progressBar.freeze()
        }

        renderTimer?.cancel()
        terminal.clearLiveRegion()
        stopped = true

        Self.lock.lock()
        Self.multiBars.removeAll { $0 === self }
        Self.lock.unlock()
    }
}

public extension MultiBar {
    func addSingleBar(
        name: String? = nil,
        symbol: ColoredSymbol? = nil,
        total: Int = 0,
        progressBarSizeMultiplier: Double = 1
    ) -> SingleBar {
        addSingleBar(options: SingleBarOptions(
            symbol: symbol,
            name: name,
            progressBarSizeMultiplier: progressBarSizeMultiplier,
            total: total
        ))
    }
}
