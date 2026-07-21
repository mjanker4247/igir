import Algorithms
import Foundation

/// Static array utility functions.
public enum ArrayUtil {
    /// Filter elements to only unique values, using the result of a mapper function to test equality.
    public static func filterUniqueMapped<T, U: Hashable>(
        _ mapper: @escaping (T) -> U
    ) -> (T, Int, [T]) -> Bool {
        var seenMappedValues = Set<U>()
        return { value, _, values in
            if values.count <= 1 {
                return true
            }
            let mapped = mapper(value)
            if !seenMappedValues.contains(mapped) {
                seenMappedValues.insert(mapped)
                return true
            }
            return false
        }
    }

    /// Reduce elements in an array to chunks of the given limit.
    public static func reduceChunk<T>(_ limit: Int) -> ([[T]], T, Int, [T]) -> [[T]] {
        { previous, _, idx, array in
            if idx == 0 {
                if limit <= 0 {
                    return [array]
                }
                return array.chunks(ofCount: limit).map(Array.init)
            }
            return previous
        }
    }

    /// Reduce elements in an array to only unique values.
    public static func reduceUnique<T: Hashable>() -> ([T], T, Int, [T]) -> [T] {
        { _, _, idx, array in
            if idx == 0 {
                return Array(array.uniqued())
            }
            return array
        }
    }

    /// Return unique elements preserving order.
    public static func unique<T: Hashable>(_ array: [T]) -> [T] {
        Array(array.uniqued())
    }

    /// Return unique elements by mapped key preserving order.
    public static func uniqueBy<T, U: Hashable>(_ array: [T], _ mapper: (T) -> U) -> [T] {
        var seen = Set<U>()
        return array.filter { value in
            let key = mapper(value)
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
    }
}
