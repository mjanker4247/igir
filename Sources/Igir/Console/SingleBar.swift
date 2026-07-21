import Foundation

public struct SingleBarOptions: Sendable {
    public var displayDelay: UInt64?
    public var indentSize: Int
    public var symbol: ColoredSymbol?
    public var name: String?
    public var showProgressNewline: Bool
    public var progressBarSizeMultiplier: Double
    public var progressFormatter: @Sendable (Int) -> String
    public var completed: Int
    public var inProgress: Int
    public var total: Int
    public var finishedMessage: String?

    public init(
        displayDelay: UInt64? = nil,
        indentSize: Int = 0,
        symbol: ColoredSymbol? = nil,
        name: String? = nil,
        showProgressNewline: Bool = true,
        progressBarSizeMultiplier: Double = 1,
        progressFormatter: (@Sendable (Int) -> String)? = nil,
        completed: Int = 0,
        inProgress: Int = 0,
        total: Int = 0,
        finishedMessage: String? = nil
    ) {
        self.displayDelay = displayDelay
        self.indentSize = indentSize
        self.symbol = symbol
        self.name = name
        self.showProgressNewline = showProgressNewline
        self.progressBarSizeMultiplier = progressBarSizeMultiplier
        self.progressFormatter = progressFormatter ?? { IntlUtil.toLocaleString($0) }
        self.completed = completed
        self.inProgress = inProgress
        self.total = total
        self.finishedMessage = finishedMessage
    }
}

private let chalkProgressCompleteDefault: @Sendable (String) -> String = { AnsiColor.wrap(AnsiColor.reset, $0) }
private let chalkProgressInProgress: @Sendable (String) -> String = { AnsiColor.wrap(AnsiColor.blackBright, $0) }
private let chalkProgressIncomplete: @Sendable (String) -> String = { AnsiColor.wrap(AnsiColor.ansi256_240, $0) }

private let barCompleteChar = isUnicodeSupported() ? "■" : "▬"
private let barInProgressChar = isUnicodeSupported() ? "■" : "▬"
private let barIncompleteChar = isUnicodeSupported() ? "■" : "▬"
private let defaultEta = "--:--:--"

private func clamp(_ value: Int?, min minValue: Int, max maxValue: Int) -> Int {
    Swift.min(Swift.max(value ?? 0, minValue), maxValue)
}

/// A single progress bar within a MultiBar.
public final class SingleBar: ProgressBar, @unchecked Sendable {
    private static let barSize = 30

    private weak var multiBar: MultiBar?
    private var displayDelay: UInt64?
    private var displayCreated: UInt64?
    private let indentSize: Int
    private var symbol: ColoredSymbol?
    private var name: String?
    private let showProgressNewline: Bool
    private let progressBarSizeMultiplier: Double
    private let progressFormatter: @Sendable (Int) -> String
    private var completed: Int
    private var inProgress: Int
    private var total: Int
    private var finishedMessage: String?

    private(set) var lastOutput: String?

    private var lastFormattedCompletedValue: Int?
    private var lastFormattedCompleted = ""
    private var lastFormattedTotalValue: Int?
    private var lastFormattedTotal = ""

    private var valueTimeBuffer: [[Double]] = []
    private var valueTimeBufferIndex = 0
    private var valueTimeBufferSize = 0
    private var lastEtaCalculatedTime: UInt64 = 0
    private var lastEtaCalculated = 0.0
    private var lastEtaFormatTime: UInt64 = 0
    private var lastEtaFormatted = defaultEta

    init(multiBar: MultiBar, options: SingleBarOptions = SingleBarOptions()) {
        self.multiBar = multiBar
        if let displayDelay = options.displayDelay {
            self.displayDelay = displayDelay
            self.displayCreated = TimeUtil.hrtimeMillis()
        }
        self.indentSize = options.indentSize
        self.symbol = options.symbol
        self.name = options.name
        self.showProgressNewline = options.showProgressNewline
        self.progressBarSizeMultiplier = options.progressBarSizeMultiplier
        self.progressFormatter = options.progressFormatter
        self.completed = options.completed
        self.inProgress = options.inProgress
        self.total = options.total
        self.finishedMessage = options.finishedMessage
    }

    public func addChildBar(options: SingleBarOptions = SingleBarOptions()) -> ProgressBar {
        guard let multiBar else { return self }
        var childOptions = options
        childOptions.indentSize = indentSize + (symbol?.symbol.isEmpty == false ? 2 : 0)
        childOptions.progressBarSizeMultiplier = progressBarSizeMultiplier / 2
        childOptions.showProgressNewline = false
        return multiBar.addSingleBar(options: childOptions, parentSingleBar: self)
    }

    public func getIndentSize() -> Int { indentSize }
    public func getSymbol() -> ColoredSymbol? { symbol }

    public func setSymbol(_ symbol: ColoredSymbol) {
        if self.symbol?.symbol == symbol.symbol { return }
        self.symbol = symbol
        multiBar?.clearAndRender()
    }

    public func getName() -> String? { name }

    public func setName(_ name: String) {
        if self.name == name { return }
        self.name = name
        multiBar?.clearAndRender()
    }

    public func resetProgress(_ total: Int) {
        if displayDelay != nil {
            displayCreated = TimeUtil.hrtimeMillis()
        }
        completed = 0
        inProgress = 0
        self.total = total
        valueTimeBuffer = []
        valueTimeBufferIndex = 0
        valueTimeBufferSize = 0
    }

    public func incrementCompleted(_ increment: Int = 1) {
        completed += increment
        inProgress = max(inProgress - increment, 0)
    }

    public func setCompleted(_ completed: Int) { self.completed = completed }
    public func incrementInProgress(_ increment: Int = 1) { inProgress += increment }
    public func setInProgress(_ inProgress: Int) { self.inProgress = inProgress }
    public func incrementTotal(_ increment: Int = 1) { total += increment }
    public func setTotal(_ total: Int) { self.total = total }

    public func finish(_ finishedMessage: String? = nil) {
        if symbol?.symbol.isEmpty == false {
            symbol = ProgressBarSymbol.done
        }
        if total > 0 {
            completed = total
        } else {
            completed = 1
        }
        inProgress = 0
        self.finishedMessage = finishedMessage
    }

    public func freeze() { multiBar?.freezeSingleBar(self) }
    public func delete() { multiBar?.removeSingleBar(self) }

    public func format() -> String {
        if let displayDelay, let displayCreated,
           completed >= total || TimeUtil.hrtimeMillis(displayCreated) < displayDelay {
            return ""
        }
        self.displayDelay = nil

        var output = String(repeating: " ", count: indentSize)

        if let symbol, !symbol.symbol.isEmpty {
            output += symbol.color("\(symbol.symbol) ")
        }

        if let finishedMessage {
            output += "\(name ?? "") \(chalkProgressInProgress("»")) \(finishedMessage)"
            lastOutput = output
            return output
        }

        if !showProgressNewline {
            output += "\(getBar()) "
        }

        if let name {
            output += "\(name) "
        }

        if showProgressNewline {
            let innerIndent = indentSize + (symbol?.symbol.isEmpty == false ? 2 : 0)
            output += "\n\(String(repeating: " ", count: innerIndent))\(getBar()) "
        }

        lastOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return lastOutput ?? ""
    }

    private func getBar() -> String {
        var bar = ""
        let symbolColor = (indentSize == 0 ? symbol?.color : nil) ?? chalkProgressCompleteDefault
        let barSize = Int(floor(Double(Self.barSize) * progressBarSizeMultiplier)) - indentSize - (symbol?.symbol.isEmpty == false ? 2 : 0)

        let actualCompleteSize = total > 0
            ? Int(floor(Double(clamp(completed, min: 0, max: total)) / Double(total) * Double(barSize)))
            : 0
        bar += symbolColor(String(repeating: barCompleteChar, count: max(actualCompleteSize, 0)))

        let inProgressSize = total > 0 ? Int(ceil(Double(clamp(inProgress, min: 0, max: total)) / Double(total) * Double(barSize))) : 0
        bar += chalkProgressInProgress(String(repeating: barInProgressChar, count: max(inProgressSize, 0)))

        let incompleteSize = barSize - inProgressSize - actualCompleteSize
        bar += chalkProgressIncomplete(String(repeating: barIncompleteChar, count: max(incompleteSize, 0)))
        bar += " "

        if completed != lastFormattedCompletedValue {
            lastFormattedCompletedValue = completed
            lastFormattedCompleted = progressFormatter(completed)
        }
        if total != lastFormattedTotalValue {
            lastFormattedTotalValue = total
            lastFormattedTotal = progressFormatter(total)
        }

        let paddedCompleted = lastFormattedCompleted.padding(
            toLength: max(lastFormattedTotal.count, indentSize > 0 ? 7 : 0),
            withPad: " ",
            startingAt: 0
        )
        let paddedTotal = lastFormattedTotal.padding(toLength: indentSize > 0 ? 7 : 0, withPad: " ", startingAt: 0)
        bar += "\(symbolColor(paddedCompleted))/\(chalkProgressInProgress(paddedTotal)) "

        if completed > 0 || indentSize > 0 {
            bar += chalkProgressIncomplete("[\(getEtaFormatted())]")
        }

        return bar.trimmingCharacters(in: .whitespaces)
    }

    private func getEtaFormatted() -> String {
        if completed == 0 { return defaultEta }

        let etaSeconds = calculateEta()
        let timeNow = TimeUtil.hrtimeMillis()
        let elapsedMs = timeNow &- lastEtaFormatTime
        if etaSeconds > 60 && elapsedMs < 5000 {
            return lastEtaFormatted
        }
        lastEtaFormatTime = timeNow

        if Int(floor(etaSeconds)) < 0 {
            lastEtaFormatted = defaultEta
            return lastEtaFormatted
        }

        let hours = Int(floor(etaSeconds / 3600))
        let minutes = Int(floor((etaSeconds.truncatingRemainder(dividingBy: 3600)) / 60))
        let seconds = Int(ceil(etaSeconds)) % 60
        lastEtaFormatted = String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        return lastEtaFormatted
    }

    private func calculateEta() -> Double {
        let timeNow = TimeUtil.hrtimeMillis()
        let elapsedMs = timeNow &- lastEtaCalculatedTime
        if elapsedMs < 50 { return lastEtaCalculated }
        lastEtaCalculatedTime = timeNow

        let maxBufferSize = clamp(max(total / 10, 25), min: 25, max: 50)

        if valueTimeBuffer.count != maxBufferSize {
            valueTimeBuffer = Array(repeating: [], count: maxBufferSize)
            valueTimeBufferIndex = 0
            valueTimeBufferSize = 0
        }

        valueTimeBuffer[valueTimeBufferIndex] = [Double(completed), Double(Date().timeIntervalSince1970 * 1000)]
        valueTimeBufferIndex = (valueTimeBufferIndex + 1) % maxBufferSize
        valueTimeBufferSize = min(valueTimeBufferSize + 1, maxBufferSize)

        let points = valueTimeBufferSize < maxBufferSize
            ? Array(valueTimeBuffer.prefix(valueTimeBufferSize))
            : valueTimeBuffer

        guard let line = LinearRegression.line(points: points) else { return -1 }
        let doneTime = line.predict(Double(total))
        if doneTime.isNaN { return -1 }
        let remaining = (doneTime - Double(Date().timeIntervalSince1970 * 1000)) / 1000
        if !remaining.isFinite { return -1 }
        lastEtaCalculated = max(remaining, 0)
        return lastEtaCalculated
    }
}

private enum LinearRegression {
    struct Line {
        let m: Double
        let b: Double
        func predict(_ x: Double) -> Double { m * x + b }
    }

    static func line(points: [[Double]]) -> Line? {
        guard points.count >= 2 else { return nil }
        let xs = points.map(\.[0])
        let ys = points.map(\.[1])
        let n = Double(points.count)
        let sumX = xs.reduce(0, +)
        let sumY = ys.reduce(0, +)
        let sumXY = zip(xs, ys).map(*).reduce(0, +)
        let sumXX = xs.map { $0 * $0 }.reduce(0, +)
        let denominator = n * sumXX - sumX * sumX
        if denominator == 0 { return nil }
        let m = (n * sumXY - sumX * sumY) / denominator
        let b = (sumY - m * sumX) / n
        return Line(m: m, b: b)
    }
}
