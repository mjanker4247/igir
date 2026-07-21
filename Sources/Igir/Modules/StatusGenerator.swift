import Foundation

/// Generate the status for a DAT and print a short status to the progress bar.
public final class StatusGenerator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: StatusGenerator.self))
    }

    public func generate(dat: any DAT, candidates: [WriteCandidate]) -> DATStatus {
        prefixedLogger.trace("\(dat.getName()): generating ROM statuses")
        let datStatus = DATStatus(options: options, dat: dat, candidates: candidates)
        prefixedLogger.trace("\(dat.getName()): done generating ROM statuses")
        return datStatus
    }
}
