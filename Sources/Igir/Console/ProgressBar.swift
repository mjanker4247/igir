import Foundation

public struct ColoredSymbol: Sendable {
    public let symbol: String
    public let color: @Sendable (String) -> String

    public init(symbol: String, color: @escaping @Sendable (String) -> String) {
        self.symbol = symbol
        self.color = color
    }
}

private let unicodeSupported = isUnicodeSupported()

public enum ProgressBarSymbol {
    public static let none = ColoredSymbol(symbol: "", color: { AnsiColor.wrap(AnsiColor.reset, $0) })
    public static let waiting = ColoredSymbol(
        symbol: unicodeSupported ? "⋯" : "…",
        color: { AnsiColor.wrap(AnsiColor.grey, $0) }
    )
    public static let done = ColoredSymbol(
        symbol: unicodeSupported ? "✓" : "√",
        color: { AnsiColor.wrap(AnsiColor.green, $0) }
    )
    public static let fileScanning = ColoredSymbol(
        symbol: unicodeSupported ? "↻" : "○",
        color: { AnsiColor.wrap(AnsiColor.magenta, $0) }
    )
    public static let datDownloading = ColoredSymbol(symbol: "↓", color: { AnsiColor.wrap(AnsiColor.magenta, $0) })
    public static let datParsing = ColoredSymbol(symbol: "Σ", color: { AnsiColor.wrap(AnsiColor.magenta, $0) })
    public static let romHashing = ColoredSymbol(symbol: "#", color: { AnsiColor.wrap(AnsiColor.magenta, $0) })
    public static let romHeaderDetection = ColoredSymbol(symbol: "^", color: { AnsiColor.wrap(AnsiColor.magenta, $0) })
    public static let romTrimmingDetection = ColoredSymbol(
        symbol: unicodeSupported ? "⌵" : "v",
        color: { AnsiColor.wrap(AnsiColor.magenta, $0) }
    )
    public static let romIndexing = ColoredSymbol(symbol: "♦", color: { AnsiColor.wrap(AnsiColor.magenta, $0) })
    public static let patchParsing = ColoredSymbol(
        symbol: unicodeSupported ? "ℙ" : "P",
        color: { AnsiColor.wrap(AnsiColor.magenta, $0) }
    )
    public static let datGroupingSimilar = ColoredSymbol(symbol: "∩", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let datMergeSplit = ColoredSymbol(symbol: "↔", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let datFiltering = ColoredSymbol(symbol: "∆", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let datPreferring = ColoredSymbol(
        symbol: unicodeSupported ? "⇅" : "↨",
        color: { AnsiColor.wrap(AnsiColor.cyan, $0) }
    )
    public static let candidateGenerating = ColoredSymbol(symbol: "Σ", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let candidatePatching = ColoredSymbol(
        symbol: unicodeSupported ? "ℙ" : "P",
        color: { AnsiColor.wrap(AnsiColor.cyan, $0) }
    )
    public static let candidateExtensionCorrection = ColoredSymbol(symbol: ".", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let candidateHashing = ColoredSymbol(symbol: "#", color: { AnsiColor.wrap(AnsiColor.cyan, $0) })
    public static let candidateValidating = ColoredSymbol(
        symbol: unicodeSupported ? "≟" : "?",
        color: { AnsiColor.wrap(AnsiColor.cyan, $0) }
    )
    public static let candidateCombining = ColoredSymbol(
        symbol: unicodeSupported ? "∪" : "U",
        color: { AnsiColor.wrap(AnsiColor.cyan, $0) }
    )
    public static let testing = ColoredSymbol(
        symbol: unicodeSupported ? "≟" : "?",
        color: { AnsiColor.wrap(AnsiColor.yellow, $0) }
    )
    public static let writing = ColoredSymbol(
        symbol: unicodeSupported ? "✎" : "»",
        color: { AnsiColor.wrap(AnsiColor.yellow, $0) }
    )
    public static let recycling = ColoredSymbol(
        symbol: unicodeSupported ? "♻" : "»",
        color: { AnsiColor.wrap(AnsiColor.blue, $0) }
    )
    public static let deleting = ColoredSymbol(
        symbol: unicodeSupported ? "✕" : "X",
        color: { AnsiColor.wrap(AnsiColor.red, $0) }
    )
}

public typealias ProgressCallback = @Sendable (Int, Int) -> Void

/// A single progress bar presenting completion information about an operation.
public protocol ProgressBar: AnyObject {
    func addChildBar(options: SingleBarOptions) -> ProgressBar
    func setSymbol(_ symbol: ColoredSymbol)
    func getName() -> String?
    func setName(_ name: String)
    func resetProgress(_ total: Int)
    func incrementCompleted(_ increment: Int)
    func setCompleted(_ current: Int)
    func incrementInProgress(_ increment: Int)
    func setInProgress(_ inProgress: Int)
    func incrementTotal(_ increment: Int)
    func setTotal(_ total: Int)
    func finish(_ finishedMessage: String?)
    func freeze()
    func delete()
    func format() -> String
}

public extension ProgressBar {
    func finishWithItems(count: Int, noun: String, verb: String) {
        var pluralSuffix = "s"
        let lower = noun.lowercased()
        if lower.hasSuffix("ch") || lower.hasSuffix("s") {
            pluralSuffix = "es"
        }
        finish("\(IntlUtil.toLocaleString(count)) \(noun.trimmingCharacters(in: .whitespaces))\(count == 1 ? "" : pluralSuffix) \(verb)")
    }
}
