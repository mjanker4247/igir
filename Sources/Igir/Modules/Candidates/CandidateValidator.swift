import Foundation

/// Validate candidates for write-ability after all generation and filtering has happened.
public final class CandidateValidator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateValidator.self))
    }

    public func validate(dat: any DAT, candidates: [WriteCandidate]) async -> [WriteCandidate] {
        guard options.shouldWrite() else { return [] }
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to validate")
            return []
        }

        prefixedLogger.trace("\(dat.getName()): validating candidates")
        progressBar.setSymbol(ProgressBarSymbol.candidateValidating)
        progressBar.resetProgress(candidates.count)

        let conflicted = validateUniqueOutputPaths(dat: dat, candidates: candidates)
        if !conflicted.isEmpty { return conflicted }

        prefixedLogger.trace("\(dat.getName()): done validating candidates")
        return []
    }

    private func validateUniqueOutputPaths(dat: DAT, candidates: [WriteCandidate]) -> [WriteCandidate] {
        var outputPathsToCandidates: [String: [WriteCandidate]] = [:]
        for candidate in candidates {
            for romWithFiles in candidate.getRomsWithFiles() {
                let key = romWithFiles.getOutputFile().getFilePath()
                outputPathsToCandidates[key, default: []].append(candidate)
            }
        }

        return outputPathsToCandidates.compactMap { outputPath, pathCandidates -> [WriteCandidate]? in
            let uniqueCandidates = pathCandidates
                .uniqued(by: { $0.getGame().hashCode() })
                .sorted { $0.getName().localizedCompare($1.getName()) == .orderedAscending }

            guard uniqueCandidates.count > 1 else { return nil }

            let uniqueInputFiles = uniqueCandidates
                .flatMap { $0.getRomsWithFiles() }
                .map { $0.getInputFile() }
                .uniqued(by: { $0.toString() })

            guard uniqueInputFiles.count > 1 else { return nil }

            var message = "\(dat.getName()): multiple games writing to the same output path: \(outputPath)"
            for candidate in uniqueCandidates {
                message += "\n  \(candidate.getName())"
            }
            prefixedLogger.error(message)
            return uniqueCandidates
        }
        .flatMap { $0 }
        .uniqued(by: { $0.hashCode() })
    }
}

private extension Array {
    func uniqued<T: Hashable>(by selector: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(selector($0)).inserted }
    }

    func uniqued<T: Hashable>(by keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }

    func uniqued() -> [Element] where Element: Hashable {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
