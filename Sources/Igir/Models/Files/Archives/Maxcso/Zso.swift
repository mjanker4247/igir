import Foundation

public final class Zso: Maxcso, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".zso"] }
    public override func getExtension() -> String { ".zso" }
}

