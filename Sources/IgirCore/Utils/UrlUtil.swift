import Foundation

public enum UrlUtil {
    /// Returns whether the input can be parsed as a URL.
    public static func canParse(_ input: String, base: String? = nil) -> Bool {
        if base == nil && !input.contains("://") {
            return false
        }
        guard let url = URL(string: input, relativeTo: base.flatMap { URL(string: $0) })?.absoluteURL else {
            return false
        }
        guard let scheme = url.scheme, !scheme.isEmpty else {
            return false
        }
        #if os(Windows)
        return scheme.count > 2
        #else
        return true
        #endif
    }
}
