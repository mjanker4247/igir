import Foundation

/// Validate un-merged, split, and merged ROM sets for playability.
public final class CandidateMergeSplitValidator: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidateMergeSplitValidator.self))
    }

    @discardableResult
    public func validate(dat: any DAT, candidates: [WriteCandidate]) async -> [String] {
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to validate merged & split ROM sets for")
            return []
        }

        prefixedLogger.trace("\(dat.getName()): validating merged & split ROM sets")
        progressBar.setSymbol(ProgressBarSymbol.candidateValidating)
        progressBar.resetProgress(candidates.count)

        let datGamesIndexed = Dictionary(uniqueKeysWithValues: dat.getGames().map { ($0.getName(), $0) })
        let candidatesIndexed = Dictionary(
            uniqueKeysWithValues: candidates
                .filter { !$0.getRomsWithFiles().isEmpty }
                .map { ($0.getGame().getName(), $0) }
        )

        let missingGames = candidates
            .filter { !$0.getRomsWithFiles().isEmpty }
            .map { $0.getGame() }
            .uniqued(by: { $0.hashCode() })
            .flatMap { game -> [String] in
                var missingDependencies: [String] = []

                if options.getMergeRoms() == .split,
                   let cloneOf = game.getCloneOf(),
                   candidatesIndexed[cloneOf] == nil {
                    missingDependencies.append(cloneOf)
                }

                if options.getMergeRoms() != .fullNonMerged {
                    let missingDeviceGames = game.getDeviceRefs()
                        .compactMap { datGamesIndexed[$0.getName()] }
                        .filter { !$0.getRoms().isEmpty }
                        .compactMap { deviceGame -> String? in
                            candidatesIndexed[deviceGame.getName()] == nil ? deviceGame.getName() : nil
                        }
                        .sorted()
                    missingDependencies.append(contentsOf: missingDeviceGames)
                }

                if !missingDependencies.isEmpty {
                    prefixedLogger.warn(
                        "\(dat.getName()): \(game.getName()): missing dependent ROM set\(missingDependencies.count == 1 ? "" : "s"): \(missingDependencies.joined(separator: ", "))"
                    )
                }
                return missingDependencies
            }

        prefixedLogger.trace("\(dat.getName()): done validating merged & split ROM sets")
        return missingGames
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
}
