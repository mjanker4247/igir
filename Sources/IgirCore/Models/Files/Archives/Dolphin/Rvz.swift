import Foundation

public final class Rvz: Dolphin, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".rvz"] }
    public override func getExtension() -> String { ".rvz" }
}

