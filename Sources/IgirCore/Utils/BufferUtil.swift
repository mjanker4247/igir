import Foundation

public enum BufferUtil {
    /// Collect all bytes from an async sequence into a single `Data` value.
    public static func fromReadable<S: AsyncSequence>(_ readable: S) async throws -> Data where S.Element == Data {
        var chunks: [Data] = []
        for try await chunk in readable {
            chunks.append(chunk)
        }
        return chunks.reduce(into: Data()) { $0.append($1) }
    }

    /// Collect all bytes from a throwing closure that yields chunks.
    public static func fromReadable(_ readable: @escaping () async throws -> Data?) async throws -> Data {
        var result = Data()
        while let chunk = try await readable() {
            result.append(chunk)
        }
        return result
    }
}
