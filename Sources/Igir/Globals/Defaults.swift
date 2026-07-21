import Foundation

/// Globals determined at startup, used widely across the application.
public enum Defaults {
    /// A reasonable max of filesystem threads for operations such as concurrent lstat calls.
    public static let maxFsThreads = 100

    /// Default number of DATs to process at once.
    public static let datDefaultThreads = 2

    /// A reasonable max number of files to write at once.
    public static let fileReaderDefaultThreads = 6

    /// Max number of archive entries to process at once per archive.
    public static let archiveEntryScannerThreadsPerArchive = fileReaderDefaultThreads / 2

    /// Max number of ROM release candidates to write at once.
    public static let romWriterDefaultThreads = fileReaderDefaultThreads / 2

    /// Additional retry attempts when a write or test fails.
    public static let romWriterAdditionalRetries = 2

    /// Max number of files to recycle/delete at once.
    public static let outputCleanerBatchSize = 100

    /// Chunk size for reading and writing files (64 KiB, Node.js v22 default).
    public static let fileReadingChunkSize = 64 * 1024

    /// Max size of file contents to store in memory vs temp files (64 MiB).
    public static let maxMemoryFileSize = 64 * 1024 * 1024
}
