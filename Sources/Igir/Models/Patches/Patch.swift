import Foundation

public typealias FsReadCallback = @Sendable (Int, Int?) -> Void

/// Base class for ROM patches.
open class Patch: @unchecked Sendable {
    private let file: File
    private let crcBefore: String
    private let crcAfter: String?
    private let sizeAfter: Int?

    public init(file: File, crcBefore: String, crcAfter: String? = nil, sizeAfter: Int? = nil) {
        self.file = file
        self.crcBefore = crcBefore.lowercased().padding(toLength: 8, withPad: "0", startingAt: 0)
        self.crcAfter = crcAfter?.lowercased().padding(toLength: 8, withPad: "0", startingAt: 0)
        self.sizeAfter = sizeAfter
    }

    public static func getCrcFromPath(_ fileBasename: String) throws -> String {
        let pattern = try NSRegularExpression(pattern: #"(^|[^a-z0-9])(0x)?([a-f0-9]{8})([^a-z0-9]|$)"#, options: .caseInsensitive)
        let range = NSRange(fileBasename.startIndex..., in: fileBasename)
        guard let match = pattern.firstMatch(in: fileBasename, range: range), match.numberOfRanges >= 4 else {
            throw IgirException("couldn't parse base file CRC for patch: \(fileBasename)")
        }
        return (fileBasename as NSString).substring(with: match.range(at: 3)).lowercased()
    }

    public func getFile() -> File { file }
    public func getCrcBefore() -> String { crcBefore }
    public func getCrcAfter() -> String? { crcAfter }
    public func getSizeAfter() -> Int? { sizeAfter }

    public func getRomName() -> String {
        let base = (file.getExtractedFilePath() as NSString).deletingPathExtension
        return base.replacingOccurrences(of: crcBefore, with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    open func toString() -> String {
        var s = "\(file.toString()) (\(crcBefore) → \(crcAfter ?? "????????")"
        if let sizeAfter, sizeAfter > 0 { s += ", \(FsUtil.sizeReadable(sizeAfter))" }
        return s + ")"
    }

    open func createPatchedFile(inputRomFile: File, outputRomPath: String, callback: FsReadCallback? = nil) async throws {
        throw IgirException("not yet implemented")
    }

    public static func readUpsUint(_ fp: IOFile) async throws -> Int {
        var data = 0
        var shift = 1
        while !fp.isEOF() {
            let x = try await fp.readNext(1)[0]
            data += Int(x & 0x7f) * shift
            if x & 0x80 != 0 { break }
            shift <<= 7
            data += shift
        }
        return data
    }

    public static func readVcdiffUintFromFile(_ fp: IOFile) async throws -> Int {
        var num = 0
        while !fp.isEOF() {
            let bits = try await fp.readNext(1)[0]
            num = (num << 7) + Int(bits & 0x7f)
            if bits & 0x80 == 0 { break }
        }
        return num
    }

    public static func readVcdiffUintFromBuffer(_ buffer: Data, offset: Int = 0) -> (Int, Int) {
        var num = 0
        var lastOffset = offset
        while lastOffset < buffer.count {
            let bits = buffer[lastOffset]
            lastOffset += 1
            num = (num << 7) + Int(bits & 0x7f)
            if bits & 0x80 == 0 { break }
        }
        return (num, lastOffset)
    }
}

