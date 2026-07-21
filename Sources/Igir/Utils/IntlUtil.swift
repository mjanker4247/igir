import Foundation

/// Polyfill functionality for locale-aware number formatting.
public enum IntlUtil {
    private static var paddedNumberFormatterCache: [Int?: NumberFormatter] = [:]
    private static let cacheLock = NSLock()

    /// Returns a string with a language-sensitive representation of a number.
    public static func toLocaleString(_ number: Int, minimumIntegerDigits: Int? = nil) -> String {
        paddedNumberFormatter(minimumIntegerDigits: minimumIntegerDigits).string(from: NSNumber(value: number)) ?? "\(number)"
    }

    private static func paddedNumberFormatter(minimumIntegerDigits: Int?) -> NumberFormatter {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        if let cached = paddedNumberFormatterCache[minimumIntegerDigits] {
            return cached
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        if let minimumIntegerDigits {
            formatter.minimumIntegerDigits = minimumIntegerDigits
        }
        paddedNumberFormatterCache[minimumIntegerDigits] = formatter
        return formatter
    }
}
