import Crypto
import Foundation
import IgirZlib

/// File checksum hashing using swift-crypto (MD5/SHA1/SHA256) and zlib CRC32.
public final class FileChecksumsService: @unchecked Sendable {
    public static let shared = FileChecksumsService()
    private init() {}

    public func hashData(_ data: Data, checksumBitmask: ChecksumBitmask) async throws -> ChecksumValues {
        guard !checksumBitmask.isEmpty else { return ChecksumValues(size: data.count) }
        return hashBuffer(data, checksumBitmask: checksumBitmask)
    }

    public func hashFile(
        _ filePath: String,
        checksumBitmask: ChecksumBitmask,
        start: Int? = nil,
        end: Int? = nil,
        callback: FileChecksums.ReadCallback? = nil
    ) async throws -> ChecksumValues {
        guard !checksumBitmask.isEmpty else {
            let size = Int(await FsUtil.size(filePath))
            return ChecksumValues(size: size)
        }

        let fileURL = URL(fileURLWithPath: filePath)
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        if let start { try handle.seek(toOffset: UInt64(start)) }
        let maxBytes: Int? = {
            guard let start, let end else { return nil }
            return max(0, end - start)
        }()

        var size = 0
        var crc: UInt32 = 0
        var md5 = checksumBitmask.contains(.md5) ? Insecure.MD5() : nil
        var sha1 = checksumBitmask.contains(.sha1) ? Insecure.SHA1() : nil
        var sha256 = checksumBitmask.contains(.sha256) ? SHA256() : nil
        let computeCrc = checksumBitmask.contains(.crc32)

        while true {
            let chunk = try handle.read(upToCount: 64 * 1024)
            guard let chunk, !chunk.isEmpty else { break }
            if let maxBytes, size + chunk.count > maxBytes {
                let trimmed = chunk.prefix(maxBytes - size)
                size += trimmed.count
                if computeCrc { crc = Zlib.crc32(Data(trimmed), seed: crc) }
                md5?.update(data: trimmed)
                sha1?.update(data: trimmed)
                sha256?.update(data: trimmed)
                callback?(size, maxBytes)
                break
            }

            size += chunk.count
            if computeCrc { crc = Zlib.crc32(chunk, seed: crc) }
            md5?.update(data: chunk)
            sha1?.update(data: chunk)
            sha256?.update(data: chunk)
            callback?(size, maxBytes)
        }

        return ChecksumValues(
            crc32: computeCrc ? String(format: "%08x", crc) : nil,
            md5: md5.map { digestHex($0.finalize(), width: 32) },
            sha1: sha1.map { digestHex($0.finalize(), width: 40) },
            sha256: sha256.map { digestHex($0.finalize(), width: 64) },
            size: size
        )
    }

    private func hashBuffer(_ data: Data, checksumBitmask: ChecksumBitmask) -> ChecksumValues {
        var crc: UInt32 = 0
        if checksumBitmask.contains(.crc32) {
            crc = Zlib.crc32(data)
        }
        return ChecksumValues(
            crc32: checksumBitmask.contains(.crc32) ? String(format: "%08x", crc) : nil,
            md5: checksumBitmask.contains(.md5) ? digestHex(Insecure.MD5.hash(data: data), width: 32) : nil,
            sha1: checksumBitmask.contains(.sha1) ? digestHex(Insecure.SHA1.hash(data: data), width: 40) : nil,
            sha256: checksumBitmask.contains(.sha256) ? digestHex(SHA256.hash(data: data), width: 64) : nil,
            size: data.count
        )
    }

    private func digestHex<D: Digest>(_ digest: D, width: Int) -> String {
        ChecksumValues.normalize(digest.map { String(format: "%02x", $0) }.joined(), width: width)
    }
}
