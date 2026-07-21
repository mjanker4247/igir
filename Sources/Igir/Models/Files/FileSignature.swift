import Foundation

public enum SignaturePiece: Sendable {
    case staticValue(Data, offset: Int = 0)
    case dynamic(length: Int, offset: Int, match: @Sendable (Data) -> Bool)
}

/// Known file signature (magic bytes) for format identification.
public struct FileSignature: Sendable {
    public let extension_: String
    public let pieces: [SignaturePiece]
    public let canBeTrimmed: Bool

    public init(extension extension_: String, pieces: [SignaturePiece], canBeTrimmed: Bool = false) {
        self.extension_ = extension_
        self.pieces = pieces
        self.canBeTrimmed = canBeTrimmed
    }

    public func getExtension() -> String { extension_ }
    public func getCanBeTrimmed() -> Bool { canBeTrimmed }

    public func getName() -> String {
        Self.registry.first { $0.value.extension_ == extension_ }?.key ?? extension_
    }

    private static var registry: [String: FileSignature] = {
        var map: [String: FileSignature] = [:]
        map["elf"] = FileSignature(extension: ".elf", pieces: [.staticValue(Data([0x7F]) + Data("ELF".utf8))])
        map["7z"] = FileSignature(extension: ".7z", pieces: [.staticValue(Data([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]))])
        map["bz2"] = FileSignature(extension: ".bz2", pieces: [.staticValue(Data("BZh".utf8))])
        map["gz"] = FileSignature(extension: ".gz", pieces: [.staticValue(Data([0x1F, 0x8B, 0x08]))])
        map["zip"] = FileSignature(extension: ".zip", pieces: [.staticValue(Data([0x50, 0x4B, 0x03, 0x04]))])
        map["rar"] = FileSignature(extension: ".rar", pieces: [.staticValue(Data("Rar!".utf8))])
        map["ips"] = FileSignature(extension: ".ips", pieces: [.staticValue(Data("PATCH".utf8))])
        map["bps"] = FileSignature(extension: ".bps", pieces: [.staticValue(Data("BPS1".utf8))])
        map["ups"] = FileSignature(extension: ".ups", pieces: [.staticValue(Data("UPS1".utf8))])
        return map
    }()

    public static func signatureFromExtension(_ ext: String) -> FileSignature? {
        registry.values.first { $0.extension_.lowercased() == ext.lowercased() }
    }

    public static func signatureFromFileData(_ data: Data) -> FileSignature? {
        for sig in registry.values {
            if sig.matches(data) { return sig }
        }
        return nil
    }

    public static let signatures: [FileSignature] = Array(registry.values)

    public static func getAllSignatures() -> [FileSignature] { signatures }

    public static func signatureFromName(_ name: String) -> FileSignature? { registry[name] }

    public static func signatureFromFileStream(
        _ handle: FileHandle,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> FileSignature? {
        callback?(0, nil)
        return signatureFromFileData(try handle.readToEnd() ?? Data())
    }

    public func matches(_ data: Data) -> Bool {
        pieces.allSatisfy { piece in
            switch piece {
            case .staticValue(let value, let offset):
                guard data.count >= offset + value.count else { return false }
                return data.subdata(in: offset..<(offset + value.count)) == value
            case .dynamic(let length, let offset, let match):
                guard data.count >= offset + length else { return false }
                return match(data.subdata(in: offset..<(offset + length)))
            }
        }
    }
}
