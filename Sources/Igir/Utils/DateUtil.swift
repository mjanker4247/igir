import Foundation

private let monthsLong = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]
private let monthsShort = monthsLong.map { String($0.prefix(3)) }
private let daysLong = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
private let daysShort = daysLong.map { String($0.prefix(3)) }
private let daysMin = daysLong.map { String($0.prefix(2)) }

private func pad(_ value: Int, length: Int = 2) -> String {
    String(format: "%0*\(length)d", length, value)
}

private func ordinal(_ value: Int) -> String {
    let mod100 = value % 100
    let mod10 = value % 10
    var suffix = "th"
    if mod100 < 11 || mod100 > 13 {
        switch mod10 {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: break
        }
    }
    return "\(value)\(suffix)"
}

/// Format a date using the common subset of Moment.js display tokens in the local time zone.
public enum DateUtil {
    private static let tokenHandlers: [(String, (Date) -> String)] = [
        ("YYYY", { pad(Calendar.current.component(.year, from: $0), length: 4) }),
        ("YY", { pad(Calendar.current.component(.year, from: $0) % 100) }),
        ("MMMM", { monthsLong[Calendar.current.component(.month, from: $0) - 1] }),
        ("MMM", { monthsShort[Calendar.current.component(.month, from: $0) - 1] }),
        ("MM", { pad(Calendar.current.component(.month, from: $0)) }),
        ("M", { String(Calendar.current.component(.month, from: $0)) }),
        ("Do", { ordinal(Calendar.current.component(.day, from: $0)) }),
        ("DD", { pad(Calendar.current.component(.day, from: $0)) }),
        ("D", { String(Calendar.current.component(.day, from: $0)) }),
        ("dddd", { daysLong[Calendar.current.component(.weekday, from: $0) - 1] }),
        ("ddd", { daysShort[Calendar.current.component(.weekday, from: $0) - 1] }),
        ("dd", { daysMin[Calendar.current.component(.weekday, from: $0) - 1] }),
        ("d", { String(Calendar.current.component(.weekday, from: $0) - 1) }),
        ("HH", { pad(Calendar.current.component(.hour, from: $0)) }),
        ("H", { String(Calendar.current.component(.hour, from: $0)) }),
        ("hh", { pad(((Calendar.current.component(.hour, from: $0) + 11) % 12) + 1) }),
        ("h", { String(((Calendar.current.component(.hour, from: $0) + 11) % 12) + 1) }),
        ("mm", { pad(Calendar.current.component(.minute, from: $0)) }),
        ("m", { String(Calendar.current.component(.minute, from: $0)) }),
        ("ss", { pad(Calendar.current.component(.second, from: $0)) }),
        ("s", { String(Calendar.current.component(.second, from: $0)) }),
        ("SSS", { pad(Calendar.current.component(.nanosecond, from: $0) / 1_000_000, length: 3) }),
        ("A", { Calendar.current.component(.hour, from: $0) < 12 ? "AM" : "PM" }),
        ("a", { Calendar.current.component(.hour, from: $0) < 12 ? "am" : "pm" }),
        ("X", { String(Int($0.timeIntervalSince1970)) }),
        ("x", { String(Int($0.timeIntervalSince1970 * 1000)) }),
    ]

    private static let sortedTokens = tokenHandlers.map(\.0).sorted { $0.count > $1.count }

    public static func format(_ pattern: String, date: Date = Date()) -> String {
        var result = ""
        var index = pattern.startIndex

        while index < pattern.endIndex {
            if pattern[index] == "[" {
                if let close = pattern[index...].firstIndex(of: "]") {
                    let literalStart = pattern.index(after: index)
                    result += String(pattern[literalStart..<close])
                    index = pattern.index(after: close)
                    continue
                }
            }

            var matched = false
            for token in sortedTokens {
                if pattern[index...].hasPrefix(token) {
                    if let handler = tokenHandlers.first(where: { $0.0 == token })?.1 {
                        result += handler(date)
                    }
                    index = pattern.index(index, offsetBy: token.count, limitedBy: pattern.endIndex) ?? pattern.endIndex
                    matched = true
                    break
                }
            }

            if !matched {
                result.append(pattern[index])
                index = pattern.index(after: index)
            }
        }

        return result
    }
}
