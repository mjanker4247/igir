import Foundation

/// A ROM with matched input and desired output files.
public struct ROMWithFiles: Sendable {
    public let rom: ROM
    public let inputFile: File
    public let outputFile: File

    public init(rom: ROM, inputFile: File, outputFile: File) {
        self.rom = rom
        self.inputFile = inputFile
        self.outputFile = outputFile
    }

    public func getRom() -> ROM { rom }
    public func getInputFile() -> File { inputFile }
    public func getOutputFile() -> File { outputFile }

    public func withRom(_ rom: ROM) -> ROMWithFiles {
        guard rom.hashCode() != self.rom.hashCode() else { return self }
        return ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: outputFile)
    }

    public func withInputFile(_ inputFile: File) -> ROMWithFiles {
        guard inputFile.getFilePath() != self.inputFile.getFilePath() else { return self }
        return ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: outputFile)
    }

    public func withOutputFile(_ outputFile: File) -> ROMWithFiles {
        guard outputFile.getFilePath() != self.outputFile.getFilePath() else { return self }
        return ROMWithFiles(rom: rom, inputFile: inputFile, outputFile: outputFile)
    }

    public func hashCode() -> String {
        "\(rom.hashCode())|\(outputFile.toString())"
    }
}

