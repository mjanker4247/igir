import Foundation

/// A writable stream that discards everything written to it.
public final class NullWritable: TextOutputStream, @unchecked Sendable {
    public init() {}

    public func write(_ string: String) {}
}
