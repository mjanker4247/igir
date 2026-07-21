import Foundation
import Rainbow

/// Thin Rainbow facade for terminal styling (keeps call sites color-name stable).
public enum AnsiColor {
    public static let reset = ""
    public static let bold = "bold"
    public static let dim = "dim"
    public static let underline = "underline"

    public static let grey = "grey"
    public static let magenta = "magenta"
    public static let cyan = "cyan"
    public static let yellow = "yellow"
    public static let red = "red"
    public static let green = "green"
    public static let blue = "blue"
    public static let blueBright = "blueBright"
    public static let cyanBright = "cyanBright"
    public static let blackBright = "blackBright"
    public static let ansi256_240 = "ansi256_240"

    public static func wrap(_ color: String, _ text: String) -> String {
        guard isUnicodeSupported() else { return text }
        switch color {
        case grey, blackBright, ansi256_240: return text.lightBlack
        case magenta: return text.magenta
        case cyan: return text.cyan
        case yellow: return text.yellow
        case red: return text.red
        case green: return text.green
        case blue, blueBright: return text.lightBlue
        case cyanBright: return text.lightCyan
        case Self.bold: return text.bold
        case Self.underline: return text.underline
        case Self.dim: return text.dim
        default: return text
        }
    }
}

public func stripAnsi(_ text: String) -> String {
    text.raw
}

public func isUnicodeSupported() -> Bool {
    let env = ProcessInfo.processInfo.environment
    if env["TERM"] == "linux" { return false }
    if env["CI"] != nil { return false }
    if env["TERM"] == "dumb" { return false }
    return true
}
