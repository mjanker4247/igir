import Foundation

/// Base class for modules — classes that perform one specific action.
public class Module {
    public let progressBar: ProgressBar
    public let prefixedLogger: PrefixedLogger

    public init(progressBar: ProgressBar, loggerPrefix: String) {
        self.progressBar = progressBar
        self.prefixedLogger = Logger.shared.child(loggerPrefix)
    }
}
