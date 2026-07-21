import Foundation
import IgirCore
import Testing

@Suite("DateUtil.format")
struct DateUtilTests {
    /// Thursday, June 11th 2026, 18:52:53.330 (local calendar components).
    private static var sampleDate: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 6
        components.day = 11
        components.hour = 18
        components.minute = 52
        components.second = 53
        components.nanosecond = 330_000_000
        return Calendar.current.date(from: components)!
    }

    @Test(arguments: [
        ("YYYY", "2026"),
        ("YY", "26"),
        ("MMMM", "June"),
        ("MMM", "Jun"),
        ("MM", "06"),
        ("M", "6"),
        ("Do", "11th"),
        ("DD", "11"),
        ("D", "11"),
        ("dddd", "Thursday"),
        ("ddd", "Thu"),
        ("dd", "Th"),
        ("d", "4"),
        ("HH", "18"),
        ("H", "18"),
        ("hh", "06"),
        ("h", "6"),
        ("mm", "52"),
        ("m", "52"),
        ("ss", "53"),
        ("s", "53"),
        ("SSS", "330"),
        ("A", "PM"),
        ("a", "pm"),
    ] as [(String, String)])
    func formatsSingleToken(token: String, expected: String) {
        #expect(DateUtil.format(token, date: Self.sampleDate) == expected)
    }

    @Test
    func formatsUnixTimestampTokens() {
        let date = Self.sampleDate
        #expect(DateUtil.format("X", date: date) == String(Int(date.timeIntervalSince1970)))
        #expect(DateUtil.format("x", date: date) == String(Int(date.timeIntervalSince1970 * 1000)))
    }

    @Test(arguments: [
        ("YYYYMMDD-HHmmss", "20260611-185253"),
        ("HH:mm:ss.SSS", "18:52:53.330"),
        ("dddd, MMMM Do YYYY, h:mm:ss a", "Thursday, June 11th 2026, 6:52:53 pm"),
    ] as [(String, String)])
    func formatsMultiTokenPattern(pattern: String, expected: String) {
        #expect(DateUtil.format(pattern, date: Self.sampleDate) == expected)
    }

    @Test(arguments: [
        (1, "1st"),
        (2, "2nd"),
        (3, "3rd"),
        (4, "4th"),
        (11, "11th"),
        (12, "12th"),
        (13, "13th"),
        (21, "21st"),
        (22, "22nd"),
        (23, "23rd"),
        (31, "31st"),
    ] as [(Int, String)])
    func computesOrdinalForDay(dayOfMonth: Int, expected: String) {
        var components = DateComponents()
        components.year = 2023
        components.month = 1
        components.day = dayOfMonth
        let date = Calendar.current.date(from: components)!
        #expect(DateUtil.format("Do", date: date) == expected)
    }

    @Test
    func formatsMidnightAs12HourAM() {
        var components = DateComponents()
        components.year = 2023
        components.month = 4
        components.day = 14
        components.hour = 0
        components.minute = 5
        let midnight = Calendar.current.date(from: components)!
        #expect(DateUtil.format("h:mm a", date: midnight) == "12:05 am")
        #expect(DateUtil.format("hh A", date: midnight) == "12 AM")
    }

    @Test
    func formatsNoonAs12HourPM() {
        var components = DateComponents()
        components.year = 2023
        components.month = 4
        components.day = 14
        components.hour = 12
        components.minute = 0
        let noon = Calendar.current.date(from: components)!
        #expect(DateUtil.format("h a", date: noon) == "12 pm")
    }

    @Test
    func treatsBracketedTextAsLiteral() {
        #expect(DateUtil.format("[YYYY]-YYYY", date: Self.sampleDate) == "YYYY-2026")
        #expect(DateUtil.format("[]", date: Self.sampleDate) == "")
    }

    @Test
    func passesThroughSeparatorsThatAreNotTokens() {
        #expect(DateUtil.format("YYYY/MM/DD HH:mm:ss", date: Self.sampleDate) == "2026/06/11 18:52:53")
    }

    @Test
    func defaultsToCurrentTime() {
        let year = DateUtil.format("YYYY")
        #expect(year.count == 4)
        #expect(Int(year) != nil)
    }
}
