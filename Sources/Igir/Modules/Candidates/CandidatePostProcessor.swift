import Foundation

/// Finalize output file paths after patches and extension correction.
public final class CandidatePostProcessor: Module {
    private let options: Options

    public init(options: Options, progressBar: ProgressBar) {
        self.options = options
        super.init(progressBar: progressBar, loggerPrefix: String(describing: CandidatePostProcessor.self))
    }

    public func process(dat: any DAT, candidates: [WriteCandidate]) async throws -> [WriteCandidate] {
        guard !candidates.isEmpty else {
            prefixedLogger.trace("\(dat.getName()): no candidates to post-process")
            return candidates
        }

        prefixedLogger.trace("\(dat.getName()): processing candidates")
        progressBar.setSymbol(ProgressBarSymbol.candidateGenerating)
        progressBar.resetProgress(candidates.count)

        let outputFileBasenames = candidates.flatMap { candidate in
            candidate.getRomsWithFiles().map { romWithFiles in
                let outputPathParsed = try! OutputFactory.getPath(
                    options: options,
                    dat: dat,
                    game: candidate.getGame(),
                    rom: romWithFiles.getRom(),
                    inputFile: romWithFiles.getInputFile()
                )
                return outputPathParsed.name + outputPathParsed.ext
            }
        }

        let processed = candidates.map { candidate in
            postProcessCandidate(dat: dat, candidate: candidate, outputFileBasenames: outputFileBasenames)
        }

        prefixedLogger.trace("\(dat.getName()): done processing candidates")
        return processed
    }

    private func postProcessCandidate(
        dat: DAT,
        candidate: WriteCandidate,
        outputFileBasenames: [String]
    ) -> WriteCandidate {
        let newRomsWithFiles = mapRomsWithFiles(
            dat: dat,
            candidate: candidate,
            romsWithFiles: candidate.getRomsWithFiles(),
            outputFileBasenames: outputFileBasenames
        )
        return candidate.withRomsWithFiles(newRomsWithFiles)
    }

    private func mapRomsWithFiles(
        dat: DAT,
        candidate: WriteCandidate,
        romsWithFiles: [ROMWithFiles],
        outputFileBasenames: [String]
    ) -> [ROMWithFiles] {
        romsWithFiles.map { romWithFiles in
            let newOutputPath = try! OutputFactory.getPath(
                options: options,
                dat: dat,
                game: candidate.getGame(),
                rom: romWithFiles.getRom(),
                inputFile: romWithFiles.getInputFile(),
                romBasenames: outputFileBasenames
            ).format()

            if newOutputPath == romWithFiles.getOutputFile().getFilePath() {
                return romWithFiles
            }
            let newOutputFile = romWithFiles.getOutputFile().withFilePath(newOutputPath)
            return romWithFiles.withOutputFile(newOutputFile)
        }
    }
}
