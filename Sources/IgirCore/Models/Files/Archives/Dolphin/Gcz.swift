import Foundation

public final class Gcz: Dolphin, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".gcz"] }
    public override func getExtension() -> String { ".gcz" }
}

