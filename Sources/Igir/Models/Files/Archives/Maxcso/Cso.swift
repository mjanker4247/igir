import Foundation

public final class Cso: Maxcso, @unchecked Sendable {
    public static func getExtensions() -> [String] { [".cso"] }
    public override func getExtension() -> String { ".cso" }
}

