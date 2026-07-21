import Foundation

public struct FileTimestamps: Sendable {
    public var modified: Date?
    public var accessed: Date?
    public var created: Date?
}

public enum TimestampUtil {
    public static func parseExtendedTimestamp(_ buffer: Data?) -> FileTimestamps? {
        guard let buffer, !buffer.isEmpty else { return nil }
        let timesCount = (buffer.count - 1) / 4
        guard timesCount > 0 else { return nil }
        var timestamps = FileTimestamps()
        var readTimes = 0
        let infoBit = buffer.readInt8(at: 0)
        if infoBit & 0x01 != 0 {
            let epoch = buffer.readInt32LE(at: 1 + readTimes * 4)
            timestamps.modified = Date(timeIntervalSince1970: TimeInterval(epoch))
            readTimes += 1
        }
        if infoBit & 0x02 != 0 {
            let epoch = buffer.readInt32LE(at: 1 + readTimes * 4)
            timestamps.accessed = Date(timeIntervalSince1970: TimeInterval(epoch))
            readTimes += 1
        }
        if infoBit & 0x04 != 0 {
            let epoch = buffer.readInt32LE(at: 1 + readTimes * 4)
            timestamps.created = Date(timeIntervalSince1970: TimeInterval(epoch))
        }
        return timestamps
    }

    public static func parseUnixExtraTimestamp(_ buffer: Data?) -> FileTimestamps? {
        guard let buffer, !buffer.isEmpty else { return nil }
        return FileTimestamps(
            modified: Date(timeIntervalSince1970: TimeInterval(buffer.readUInt32LE(at: 4))),
            accessed: Date(timeIntervalSince1970: TimeInterval(buffer.readUInt32LE(at: 0)))
        )
    }

    public static func parseNtfsExtraTimestamp(_ buffer: Data?) -> FileTimestamps? {
        guard let buffer, !buffer.isEmpty else { return nil }
        var attributes: [UInt16: Data] = [:]
        var position = 4
        while position < buffer.count {
            let tag = buffer.readUInt16LE(at: position)
            let size = Int(buffer.readUInt16LE(at: position + 2))
            let start = position + 4
            let end = start + size
            guard end <= buffer.count else { break }
            attributes[tag] = buffer.subdata(in: start..<end)
            position = end
        }
        guard let fileTimes = attributes[0x0001] else { return nil }
        let filetimeEpoch = Date(timeIntervalSince1970: 0).timeIntervalSince1970 - 11_644_473_600
        return FileTimestamps(
            modified: Date(timeIntervalSince1970: filetimeEpoch + Double(fileTimes.readUInt64LE(at: 0)) / 10_000_000),
            accessed: Date(timeIntervalSince1970: filetimeEpoch + Double(fileTimes.readUInt64LE(at: 8)) / 10_000_000),
            created: Date(timeIntervalSince1970: filetimeEpoch + Double(fileTimes.readUInt64LE(at: 16)) / 10_000_000)
        )
    }

    public static func parseInfoZipMacintoshExtraTimestamp(_ buffer: Data?) -> FileTimestamps? {
        guard let buffer, buffer.count >= 6 else { return nil }
        let flags = buffer.readUInt16LE(at: 4)
        if flags & 0x4000 != 0 { return nil }
        guard buffer.count >= 53 else { return nil }
        let macEpoch = Date(timeIntervalSince1970: -2_082_844_800) // 1904-01-01 UTC
        return FileTimestamps(
            modified: Date(timeInterval: TimeInterval(buffer.readUInt32BE(at: 49)), since: macEpoch),
            created: Date(timeInterval: TimeInterval(buffer.readUInt32BE(at: 45)), since: macEpoch)
        )
    }

    public static func parseDOSTimestamp(_ bufferTime: UInt16, _ bufferDate: UInt16) -> Date {
        let seconds = Int(bufferTime & 0x001f) * 2
        let minutes = Int((bufferTime & 0x07e0) >> 5)
        let hours = Int((bufferTime & 0xf800) >> 11)
        let day = Int(bufferDate & 0x001f)
        let month = Int((bufferDate & 0x01e0) >> 5)
        let year = 1980 + Int((bufferDate & 0xfe00) >> 9)
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hours
        components.minute = minutes
        components.second = seconds
        return Calendar.current.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}
