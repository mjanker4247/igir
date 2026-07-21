import Foundation

/// Known ROM file header used to identify and strip platform-specific headers.
public final class ROMHeader: @unchecked Sendable {
    private static let headers: [String: ROMHeader] = {
        var map: [String: ROMHeader] = [:]
        map["No-Intro_A7800.xml"] = ROMHeader(name: "No-Intro_A7800.xml", headerOffsetBytes: 1, headerValue: "415441524937383030", dataOffsetBytes: 128, headeredFileExtension: ".a78")
        map["No-Intro_LNX.xml"] = ROMHeader(name: "No-Intro_LNX.xml", headerOffsetBytes: 0, headerValue: "4C594E58", dataOffsetBytes: 64, headeredFileExtension: ".lnx", headerlessFileExtension: ".lyx")
        map["No-Intro_NES.xml"] = ROMHeader(name: "No-Intro_NES.xml", headerOffsetBytes: 0, headerValue: "4E45531A", dataOffsetBytes: 16, headeredFileExtension: ".nes")
        map["No-Intro_FDS.xml"] = ROMHeader(name: "No-Intro_FDS.xml", headerOffsetBytes: 0, headerValue: "464453", dataOffsetBytes: 16, headeredFileExtension: ".fds")
        map["SMC"] = ROMHeader(name: "SMC", headerOffsetBytes: 3, headerValue: String(repeating: "00", count: 509), dataOffsetBytes: 512, headeredFileExtension: ".smc", headerlessFileExtension: ".sfc")
        map["SMC_GAME_DOCTOR_1"] = ROMHeader(name: "SMC_GAME_DOCTOR_1", headerOffsetBytes: 0, headerValue: "00014D4520444F43544F522053462033", dataOffsetBytes: 512, headeredFileExtension: ".smc", headerlessFileExtension: ".sfc")
        map["SMC_GAME_DOCTOR_2"] = ROMHeader(name: "SMC_GAME_DOCTOR_2", headerOffsetBytes: 0, headerValue: "47414D4520444F43544F522053462033", dataOffsetBytes: 512, headeredFileExtension: ".smc", headerlessFileExtension: ".sfc")
        return map
    }()

    private static let maxHeaderLengthBytes: Int = headers.values.map {
        $0.headerOffsetBytes + $0.headerValue.count / 2
    }.max() ?? 0

    private let registryName: String
    private let headerOffsetBytes: Int
    private let headerValue: String
    private let dataOffsetBytes: Int
    private let headeredFileExtension: String
    private let headerlessFileExtension: String

    private init(
        name: String,
        headerOffsetBytes: Int,
        headerValue: String,
        dataOffsetBytes: Int,
        headeredFileExtension: String,
        headerlessFileExtension: String? = nil
    ) {
        self.registryName = name
        self.headerOffsetBytes = headerOffsetBytes
        self.headerValue = headerValue
        self.dataOffsetBytes = dataOffsetBytes
        self.headeredFileExtension = headeredFileExtension
        self.headerlessFileExtension = headerlessFileExtension ?? headeredFileExtension
    }

    public static func getSupportedExtensions() -> [String] {
        Array(Set(headers.values.map(\.headeredFileExtension))).sorted()
    }

    public static func getKnownHeaderCount() -> Int { headers.count }

    public static func headerFromName(_ name: String) -> ROMHeader? { headers[name] }

    public static func headerFromFilename(_ filePath: String) -> ROMHeader? {
        let ext = (filePath as NSString).pathExtension.lowercased()
        let dotted = ".\(ext)"
        return headers.values.first {
            $0.headeredFileExtension.lowercased() == dotted || $0.headerlessFileExtension.lowercased() == dotted
        }
    }

    public static func headerFromFileStream(_ handle: FileHandle) async throws -> ROMHeader? {
        headerFromFileData(try handle.readToEnd() ?? Data())
    }

    public static func headerFromFileData(_ data: Data) -> ROMHeader? {
        let hex = data.prefix(maxHeaderLengthBytes).map { String(format: "%02X", $0) }.joined()
        for header in headers.values {
            let start = header.headerOffsetBytes * 2
            let end = start + header.headerValue.count
            guard end <= hex.count else { continue }
            if hex[hex.index(hex.startIndex, offsetBy: start)..<hex.index(hex.startIndex, offsetBy: end)] == header.headerValue {
                return header
            }
        }
        return nil
    }

    public func getName() -> String { registryName }
    public func getDataOffsetBytes() -> Int { dataOffsetBytes }
    public func getHeaderedFileExtension() -> String { headeredFileExtension }
    public func getHeaderlessFileExtension() -> String { headerlessFileExtension }
}
