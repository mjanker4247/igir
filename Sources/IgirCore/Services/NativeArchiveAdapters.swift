import Foundation
import IgirChdman
import IgirDolphinTool
import Rainbow

/// Native archive backend adapters.
public enum ChdmanStub {
    public struct CHDInfo: Sendable {
        public let type: String
        public init(type: String) { self.type = type }
    }

    public static func info(inputFilename: String) async throws -> CHDInfo {
        let info = try Chdman.info(inputFilename: inputFilename)
        return CHDInfo(type: info.type.rawValue)
    }
}

public enum DolphinToolStub {
    public struct Info: Sendable {
        public let decompressedSize: Int
    }

    public static func info(inputFilename: String) async throws -> Info {
        let info = try DolphinTool.info(inputFilename: inputFilename)
        return Info(decompressedSize: Int(info.decompressedSize))
    }
}

public enum MaxcsoStub {
    public struct Header: Sendable {
        public let uncompressedSize: UInt64
    }

    public static func header(_ path: String) async throws -> Header {
        let size = Int(await FsUtil.size(path))
        return Header(uncompressedSize: UInt64(size))
    }

    public static func uncompressedCrc32(inputFilename: String) async throws -> String {
        let values = try await FileChecksumsService.shared.hashFile(inputFilename, checksumBitmask: .crc32)
        return values.crc32 ?? "00000000"
    }
}

public enum ConsoleColor {
    public static func format(_ text: String, percentage: Double) -> String {
        guard isUnicodeSupported() else { return text }
        switch percentage {
        case 100: return text.green
        case 75..<100: return text.lightGreen
        case 50..<75: return text.yellow
        case 25..<50: return text.lightYellow
        default: return text.red
        }
    }
}
