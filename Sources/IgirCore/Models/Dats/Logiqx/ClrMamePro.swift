import Foundation

public enum ForceMerging: String, Codable, Sendable { case none, split, full }
public enum ForceNoDump: String, Codable, Sendable { case obsolete, required, ignore }
public enum ForcePacking: String, Codable, Sendable { case zip, unzip }

public struct ClrMamePro: Codable, Sendable {
    public let header: String
    public let forceMerging: ForceMerging
    public let forceNoDump: ForceNoDump
    public let forcePacking: ForcePacking

    enum CodingKeys: String, CodingKey {
        case header
        case forceMerging = "forcemerging"
        case forceNoDump = "forcenodump"
        case forcePacking = "forcepacking"
    }

    public init(
        header: String = "",
        forceMerging: ForceMerging = .split,
        forceNoDump: ForceNoDump = .obsolete,
        forcePacking: ForcePacking = .zip
    ) {
        self.header = header
        self.forceMerging = forceMerging
        self.forceNoDump = forceNoDump
        self.forcePacking = forcePacking
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        header = try container.decodeIfPresent(String.self, forKey: .header) ?? ""
        forceMerging = try container.decodeIfPresent(ForceMerging.self, forKey: .forceMerging) ?? .split
        forceNoDump = try container.decodeIfPresent(ForceNoDump.self, forKey: .forceNoDump) ?? .obsolete
        forcePacking = try container.decodeIfPresent(ForcePacking.self, forKey: .forcePacking) ?? .zip
    }

    public func getHeader() -> String { header }
}

