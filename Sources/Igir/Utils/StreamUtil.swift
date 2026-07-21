import Foundation

public enum StreamUtil {
    /// Concatenate multiple async byte sequences into one.
    public static func concat(_ readables: [AsyncThrowingStream<Data, Error>]) -> AsyncThrowingStream<Data, Error> {
        if readables.count == 1, let only = readables.first {
            return only
        }

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    for readable in readables {
                        for try await chunk in readable {
                            continuation.yield(chunk)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Pad a byte sequence to a specified length by appending fill bytes.
    public static func padEnd(
        _ readable: AsyncThrowingStream<Data, Error>,
        maxLength: Int,
        fillByte: UInt8 = 0
    ) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            Task {
                var bytesRead = 0
                do {
                    for try await chunk in readable {
                        bytesRead += chunk.count
                        continuation.yield(chunk)
                    }
                    let remaining = maxLength - bytesRead
                    if remaining > 0 {
                        for await chunk in staticReadable(length: remaining, fillByte: fillByte) {
                            continuation.yield(chunk)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Split a byte sequence into multiple concurrent consumers (tee).
    public static func split(
        _ readable: AsyncThrowingStream<Data, Error>,
        count: Int
    ) -> [AsyncThrowingStream<Data, Error>] {
        if count == 0 { return [] }
        if count == 1 { return [readable] }

        let (stream, continuation) = AsyncThrowingStream<Data, Error>.makeStream()
        let relay = readable

        Task {
            do {
                for try await chunk in relay {
                    continuation.yield(chunk)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }

        return (0..<count).map { _ in
            AsyncThrowingStream { consumer in
                Task {
                    do {
                        for try await chunk in stream {
                            consumer.yield(chunk)
                        }
                        consumer.finish()
                    } catch {
                        consumer.finish(throwing: error)
                    }
                }
            }
        }
    }

    /// Generate a static sequence that emits a fixed number of fill bytes.
    public static func staticReadable(length: Int, fillByte: UInt8 = 0) -> AsyncStream<Data> {
        AsyncStream { continuation in
            var remaining = length
            let chunkSize = Defaults.fileReadingChunkSize
            while remaining > 0 {
                let size = min(chunkSize, remaining)
                continuation.yield(Data(repeating: fillByte, count: size))
                remaining -= size
            }
            continuation.finish()
        }
    }

    /// Apply transforms sequentially to a readable stream.
    public static func withTransforms(
        _ readable: AsyncThrowingStream<Data, Error>,
        transforms: [(inout Data) -> Data?]
    ) -> AsyncThrowingStream<Data, Error> {
        if transforms.isEmpty { return readable }

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    for try await chunk in readable {
                        var current: Data? = chunk
                        for transform in transforms {
                            guard var value = current else { break }
                            current = transform(&value)
                        }
                        if let output = current {
                            continuation.yield(output)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}
