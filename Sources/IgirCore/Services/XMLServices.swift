import Foundation
import SWXMLHash

/// XML parsing via SWXMLHash.
public enum XMLParserService {
    public static func parse(_ contents: String) throws -> [String: Any] {
        let indexed = XMLHash.parse(contents)
        let children = indexed.children
        guard let root = children.first else { return [:] }
        let elementName = root.element?.name ?? "root"
        return [elementName: xmlElementToObject(root)]
    }

    private static func xmlElementToObject(_ element: XMLIndexer) -> Any {
        let childElements = element.children
        if let text = element.element?.text, childElements.isEmpty {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }

        // Match TypeScript fast-xml-parser (`attributeNamePrefix: ''`): attributes are
        // flat keys on the element object so Codable DAT models can decode them.
        var object: [String: Any] = [:]
        for (key, value) in element.element?.allAttributes ?? [:] {
            object[key] = value.text
        }

        var childGroups: [String: [Any]] = [:]
        for child in childElements {
            guard let name = child.element?.name else { continue }
            childGroups[name, default: []].append(xmlElementToObject(child))
        }

        for (name, values) in childGroups {
            object[name] = values.count == 1 ? values[0] : values
        }

        if object.isEmpty, let text = element.element?.text {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return object
    }
}

/// XML serialization for DAT dictionaries.
public enum XMLBuilder {
    public static func build(_ object: [String: Any]) -> String {
        guard let (rootName, rootValue) = object.first else {
            return "<?xml version=\"1.0\"?>\n"
        }
        var lines = ["<?xml version=\"1.0\"?>"]
        lines.append(buildElement(name: rootName, value: rootValue, indent: 0))
        return lines.joined(separator: "\n") + "\n"
    }

    private static func buildElement(name: String, value: Any, indent: Int) -> String {
        let pad = String(repeating: "  ", count: indent)
        if let dict = value as? [String: Any] {
            var attributes: [String] = []
            var children: [(String, Any)] = []
            for (key, nested) in dict.sorted(by: { $0.key < $1.key }) {
                if key.hasPrefix("@") {
                    let attrName = String(key.dropFirst())
                    attributes.append("\(escapeXML(attrName))=\"\(escapeXML(stringValue(nested)))\"")
                } else {
                    children.append((key, nested))
                }
            }
            let attrString = attributes.isEmpty ? "" : " " + attributes.joined(separator: " ")
            if children.isEmpty {
                return "\(pad)<\(name)\(attrString)/>"
            }
            var lines = ["\(pad)<\(name)\(attrString)>"]
            for (childName, childValue) in children {
                if let array = childValue as? [Any] {
                    for item in array {
                        lines.append(buildElement(name: childName, value: item, indent: indent + 1))
                    }
                } else {
                    lines.append(buildElement(name: childName, value: childValue, indent: indent + 1))
                }
            }
            lines.append("\(pad)</\(name)>")
            return lines.joined(separator: "\n")
        }
        return "\(pad)<\(name)>\(escapeXML(stringValue(value)))</\(name)>"
    }

    private static func stringValue(_ value: Any) -> String {
        if let string = value as? String { return string }
        return "\(value)"
    }

    private static func escapeXML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
