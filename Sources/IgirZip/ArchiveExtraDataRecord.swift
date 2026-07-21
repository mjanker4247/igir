import Foundation

public struct ArchiveExtraDataRecord: Sendable {
    public static let signature = Data([0x50, 0x4b, 0x06, 0x08])
    private static let fixedSize = 8

    public let raw: Data
    public let extraFieldLength: UInt32
    public let extraFieldData: Data

    public static func fromFileHandle(
        _ handle: FileHandle,
        at position: UInt64
    ) throws -> ArchiveExtraDataRecord? {
        try handle.seek(toOffset: position)
        guard let fixed = try handle.read(upToCount: fixedSize),
              fixed.count == fixedSize,
              fixed.prefix(4) == signature
        else { return nil }

        let extraFieldLength = Int(fixed.readUInt32LE(at: 4))
        var extraFieldData = Data()
        if extraFieldLength > 0 {
            extraFieldData = try handle.read(upToCount: extraFieldLength) ?? Data()
        }
        return ArchiveExtraDataRecord(
            raw: fixed + extraFieldData,
            extraFieldLength: UInt32(extraFieldLength),
            extraFieldData: extraFieldData
        )
    }
}
