import Foundation

public struct DATProps: Sendable {
    public var filePath: String?

    public init(filePath: String? = nil) {
        self.filePath = filePath
    }
}

/// Base protocol for DAT classes.
public protocol DAT: AnyObject {
    var filePath: String? { get }
    func getHeader() -> Header
    func getGames() -> [Game]
    func withGames(_ games: [Game]) -> any DAT
    func isMame() -> Bool
    func getFilePath() -> String?
    func getParents() -> [Parent]
    func hasParentCloneInfo() -> Bool
    func getName() -> String
    func getDisplayName() -> String
    func getDescription() -> String?
    func getFilename() -> String
    func getRequiredRomChecksumBitmask() -> ChecksumBitmask
    func getRequiredDiskChecksumBitmask() -> ChecksumBitmask
    func toXmlDat() -> String
}

extension DAT {
    public func getFilePath() -> String? { filePath }

    public func getName() -> String { getHeader().getName().trimmingCharacters(in: .whitespacesAndNewlines) }

    public func getDisplayName() -> String {
        getName()
            .replacingOccurrences(of: "-( +-)+", with: "- ", options: .regularExpression)
            .replacingOccurrences(of: "^[ -]+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[ -]+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func getDescription() -> String? { getHeader().getDescription() }

    public func getFilename() -> String {
        var filename = getName()
        if let version = getHeader().getVersion() { filename += " (\(version))" }
        filename += ".dat"
        return FsUtil.makeLegal(filename.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public func getRequiredRomChecksumBitmask() -> ChecksumBitmask {
        var bitmask = ChecksumBitmask.none
        for game in getGames() {
            for rom in game.getRoms() {
                if rom.getCrc32() != nil && rom.getSize() > 0 { bitmask.insert(.crc32) }
                else if rom.getMd5() != nil { bitmask.insert(.md5) }
                else if rom.getSha1() != nil { bitmask.insert(.sha1) }
                else if rom.getSha256() != nil { bitmask.insert(.sha256) }
            }
        }
        return bitmask
    }

    public func getRequiredDiskChecksumBitmask() -> ChecksumBitmask {
        var bitmask = ChecksumBitmask.none
        for game in getGames() {
            for disk in game.getDisks() {
                if disk.getCrc32() != nil && disk.getSize() > 0 { bitmask.insert(.crc32) }
                else if disk.getMd5() != nil { bitmask.insert(.md5) }
                else if disk.getSha1() != nil { bitmask.insert(.sha1) }
                else if disk.getSha256() != nil { bitmask.insert(.sha256) }
            }
        }
        return bitmask
    }

    public func toXmlDat() -> String {
        XMLBuilder.build(toXmlDatObj())
    }

    public func toXmlDatObj() -> [String: Any] {
        let parentNames = Set(getParents().map { $0.getName() })
        return [
            "datafile": [
                "header": getHeader().toXmlDatObj(),
                "game": getGames().map { $0.toXmlDatObj(parentNames: parentNames) },
            ] as [String: Any],
        ]
    }
}

/// Shared parent-generation logic for concrete DAT classes.
open class DATBase: @unchecked Sendable, DAT {
    public let filePath: String?
    private var parents: [Parent] = []

    public init(_ props: DATProps = DATProps()) {
        self.filePath = props.filePath
    }

    open func getHeader() -> Header { Header() }
    open func getGames() -> [Game] { [] }
    open func withGames(_ games: [Game]) -> any DAT { self }
    open func isMame() -> Bool { false }

    public func getParents() -> [Parent] { parents }

    @discardableResult
    public func generateGameNamesToParents() -> Self {
        let games = getGames()
        guard !games.isEmpty else { return self }

        var gameNamesToParents: [String: Parent] = [:]
        var gameIdsToParents: [String: Parent] = [:]

        for game in games {
            if game.getCloneOfId() != nil { continue }
            if let id = game.getId() {
                if gameIdsToParents[id] == nil {
                    gameIdsToParents[id] = Parent(game)
                } else {
                    gameIdsToParents[id]?.addChild(game)
                }
                continue
            }
            if game.getCloneOf() != nil { continue }
            if gameNamesToParents[game.getName()] == nil {
                gameNamesToParents[game.getName()] = Parent(game)
            } else {
                gameNamesToParents[game.getName()]?.addChild(game)
            }
        }

        for game in games {
            if let cloneOfId = game.getCloneOfId() {
                if let parent = gameIdsToParents[cloneOfId] {
                    parent.addChild(game)
                } else if game.getId() != nil {
                    gameIdsToParents[cloneOfId] = Parent(game)
                }
                continue
            }
            if let cloneOf = game.getCloneOf() {
                if let parent = gameNamesToParents[cloneOf] {
                    parent.addChild(game)
                } else {
                    gameNamesToParents[cloneOf] = Parent(game)
                }
            }
        }

        parents = Array(gameIdsToParents.values) + Array(gameNamesToParents.values)
        return self
    }

    public func hasParentCloneInfo() -> Bool {
        !getParents().isEmpty && getParents().count != getGames().count
    }
}

