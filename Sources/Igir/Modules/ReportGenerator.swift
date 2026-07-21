import Foundation

/// Generate a single report file with information about every DAT processed.
public final class ReportGenerator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: ReportGenerator.self))
    }

    public func generate(
        scannedRomFiles: [File],
        cleanedOutputFiles: [String],
        datStatuses: [DATStatus]
    ) async throws {
        prefixedLogger.trace("generating report")

        let reportPath = options.getReportOutput()
        let hasAnyGamesFoundAtAll = datStatuses.contains { $0.anyGamesFound(options) }

        let matchedFileCsvs = try await datStatuses
            .filter { $0.anyGamesFound(options) || !hasAnyGamesFoundAtAll }
            .sorted { $0.getDATName().localizedCompare($1.getDATName()) == .orderedAscending }
            .asyncMap { try await $0.toCsv(options) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { idx, csv -> String in
                idx == 0 ? csv : csv.split(separator: "\n", omittingEmptySubsequences: false).dropFirst().joined(separator: "\n")
            }

        let usedFilePaths = Set(datStatuses.flatMap { $0.getInputFiles() }.map { $0.getFilePath() })
        let usedHashes = Set(datStatuses.flatMap { $0.getInputFiles() }.map { $0.hashCode() })

        let duplicateFilePaths = scannedRomFiles
            .filter { !usedFilePaths.contains($0.getFilePath()) && usedHashes.contains($0.hashCode()) }
            .map { $0.getFilePath() }
            .uniqued()
            .sorted()

        let unusedFilePaths = scannedRomFiles
            .filter { !usedFilePaths.contains($0.getFilePath()) && !usedHashes.contains($0.hashCode()) }
            .map { $0.getFilePath() }
            .uniqued()
            .sorted()

        let duplicateCsv = try await DATStatus.filesToCsv(duplicateFilePaths, status: .duplicate)
        let unusedCsv = try await DATStatus.filesToCsv(unusedFilePaths, status: .unused)
        let cleanedCsv = try await DATStatus.filesToCsv(cleanedOutputFiles, status: .deleted)

        prefixedLogger.info("writing report '\(reportPath)'")
        let reportPathDir = (reportPath as NSString).deletingLastPathComponent
        if !(await FsUtil.exists(reportPathDir)) {
            try await FsUtil.mkdir(reportPathDir, recursive: true)
        }

        let rows = (matchedFileCsvs + [duplicateCsv, unusedCsv, cleanedCsv]).filter { !$0.isEmpty }
        try await FsUtil.writeFile(reportPath, contents: rows.joined(separator: "\n"))
        prefixedLogger.trace(
            "wrote \(IntlUtil.toLocaleString(datStatuses.count)) CSV row\(datStatuses.count == 1 ? "" : "s"): \(reportPath)"
        )

        prefixedLogger.trace("done generating report")
        await progressBar.finish(reportPath)
        await progressBar.freeze()
    }
}

private extension Array {
    func uniqued<T: Hashable>(by keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }

    func uniqued() -> [Element] where Element: Hashable {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }

    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        result.reserveCapacity(count)
        for element in self {
            result.append(try await transform(element))
        }
        return result
    }
}
