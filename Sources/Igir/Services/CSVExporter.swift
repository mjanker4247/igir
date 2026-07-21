import CSV
import Foundation

/// CSV generation backed by yaslab/CSV.swift (replaces @fast-csv/format).
public enum CSVExporter {
    public static func writeToString(rows: [[String]], headers: [String]? = nil) async throws -> String {
        let output = OutputStream.toMemory()
        output.open()
        defer { output.close() }

        var writer = try CSVWriter(stream: output)
        if let headers {
            try writer.write(row: headers)
        }
        for row in rows {
            try writer.write(row: row)
        }
        writer.stream.close()

        guard let data = output.property(forKey: .dataWrittenToMemoryStreamKey) as? Data else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }
}
