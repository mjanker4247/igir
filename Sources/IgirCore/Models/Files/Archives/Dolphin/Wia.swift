import Foundation

public final class Wia: Dolphin, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".wia"] }
    public override func getExtension() -> String { ".wia" }
}

