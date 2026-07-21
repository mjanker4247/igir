import Foundation

/// Check if the current runtime version has reached EOL and log if it has.
public final class EndOfLifeChecker {
    private static let endOfSecuritySupportDates: [(Int, Date)] = [
        (4, date(2018, 4, 30)), (5, date(2016, 6, 30)), (6, date(2019, 4, 30)),
        (7, date(2017, 6, 30)), (8, date(2019, 1, 31)), (9, date(2018, 6, 30)),
        (10, date(2021, 4, 30)), (11, date(2019, 6, 30)), (12, date(2022, 4, 30)),
        (13, date(2020, 6, 1)), (14, date(2023, 4, 30)), (15, date(2021, 6, 1)),
        (16, date(2023, 9, 11)), (17, date(2022, 6, 1)), (18, date(2025, 4, 30)),
        (19, date(2023, 6, 1)), (20, date(2026, 4, 30)), (21, date(2024, 6, 1)),
        (22, date(2027, 4, 30)), (23, date(2025, 6, 1)), (24, date(2028, 4, 30)),
        (25, date(2026, 6, 1)), (26, date(2029, 4, 30)),
    ]

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public init() {}

    public func check(runtimeVersion: String, now: Date = Date()) {
        guard let major = runtimeVersion.split(separator: ".").first.flatMap({ Int($0) }) else { return }

        for (majorVersion, endOfLifeDate) in Self.endOfSecuritySupportDates where major == majorVersion {
            if now > endOfLifeDate {
                Logger.shared.warn(
                    "Runtime v\(majorVersion) reached end-of-life on \(endOfLifeDate.formatted(date: .abbreviated, time: .omitted)), you should update to an actively maintained LTS version"
                )
                return
            }
            if majorVersion % 2 == 1 {
                Logger.shared.warn(
                    "Runtime v\(majorVersion) has a very short support window (ending on \(endOfLifeDate.formatted(date: .abbreviated, time: .omitted))), you should consider using an LTS version"
                )
            }
            return
        }

        if major % 2 == 1 {
            Logger.shared.warn("Runtime v\(major) has a very short support window, you should consider using an LTS version")
        }
    }
}
