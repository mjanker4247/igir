import Foundation

/// Root object for an XML DAT (mirrors TypeScript `DATObjectProps`).
public struct DATObjectProps: @unchecked Sendable {
    public var datafile: [String: Any]?
    public var mame: [String: Any]?
    public var softwarelists: [String: Any]?
    public var softwarelist: [String: Any]?

    public init(
        datafile: [String: Any]? = nil,
        mame: [String: Any]? = nil,
        softwarelists: [String: Any]? = nil,
        softwarelist: [String: Any]? = nil
    ) {
        self.datafile = datafile
        self.mame = mame
        self.softwarelists = softwarelists
        self.softwarelist = softwarelist
    }
}

/// XML parsing helpers for DAT files.
public enum DATObject {
    public static func fromXmlString(_ xmlContents: String) throws -> DATObjectProps {
        let root = try XMLParserService.parse(xmlContents)
        return DATObjectProps(
            datafile: root["datafile"] as? [String: Any],
            mame: root["mame"] as? [String: Any],
            softwarelists: root["softwarelists"] as? [String: Any],
            softwarelist: root["softwarelist"] as? [String: Any]
        )
    }
}

/// Normalize fast-xml-parser-shaped dictionaries and decode Codable DAT models.
enum DATObjectDecode {
    private static let arrayKeys: Set<String> = [
        "game", "machine", "rom", "disk", "release", "category",
        "device_ref", "software", "softwarelist", "part", "dataarea",
    ]

    private static let knownROMStatuses: Set<String> = [
        ROMStatus.baddump.rawValue,
        ROMStatus.nodump.rawValue,
        ROMStatus.good.rawValue,
    ]

    static func decode<T: Decodable>(_ type: T.Type, from value: Any?) -> T? {
        guard let value else { return nil }
        let normalized = normalize(value)
        guard JSONSerialization.isValidJSONObject(normalized),
              let data = try? JSONSerialization.data(withJSONObject: normalized),
              let decoded = try? JSONDecoder().decode(T.self, from: data) else {
            return nil
        }
        return decoded
    }

    static func decodeArray<T: Decodable>(_ type: T.Type, from value: Any?) -> [T] {
        let items = coerceArray(value).map { normalize($0) }
        guard JSONSerialization.isValidJSONObject(items),
              let data = try? JSONSerialization.data(withJSONObject: items),
              let decoded = try? JSONDecoder().decode([T].self, from: data) else {
            return []
        }
        return decoded
    }

    static func coerceArray(_ value: Any?) -> [Any] {
        guard let value else { return [] }
        if let array = value as? [Any] { return array }
        return [value]
    }

    static func normalize(_ value: Any) -> Any {
        if var dict = value as? [String: Any] {
            if let size = dict["size"] as? String {
                if let intSize = Int(size) {
                    dict["size"] = intSize
                } else {
                    dict.removeValue(forKey: "size")
                }
            }
            if let status = dict["status"] as? String, !knownROMStatuses.contains(status) {
                dict.removeValue(forKey: "status")
            }
            for key in Array(dict.keys) {
                guard let nested = dict[key] else { continue }
                if arrayKeys.contains(key) {
                    dict[key] = coerceArray(nested).map { normalize($0) }
                } else {
                    dict[key] = normalize(nested)
                }
            }
            return dict
        }
        if let array = value as? [Any] {
            return array.map { normalize($0) }
        }
        return value
    }
}
