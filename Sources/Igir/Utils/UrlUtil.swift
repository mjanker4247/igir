import Foundation

public enum UrlUtil {
    /// Returns whether the input can be parsed as a URL, matching Node's `URL.canParse`.
    public static func canParse(_ input: String, base: String? = nil) -> Bool {
        if base == nil && !input.contains("://") {
            return false
        }
        guard let url = URL(string: input, relativeTo: base.flatMap { URL(string: $0) })?.absoluteURL else {
            return false
        }
        #if os(Windows)
        return url.scheme.map { $0.count > 2 } ?? false
        #else
        return true
        #endif
    }
}
