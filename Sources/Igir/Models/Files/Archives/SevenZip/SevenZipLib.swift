import Foundation

open class SevenZipLib: ArchiveBase, @unchecked Sendable {
    open override func getExtension() -> String { ".7z" }
}

