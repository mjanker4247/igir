import Foundation

/// Constants for temp directories, used widely across the application.
public enum Temp {
    private static var globalTempDir: String = {
        var suffix = DateUtil.format("YYYYMMDD-HHmmss")
        if ProcessInfo.processInfo.environment["NODE_ENV"] == "test"
            || ProcessInfo.processInfo.environment["IGIR_TEST"] == "1" {
            suffix += ".\(String(UInt32.random(in: 0..<UInt32.max), radix: 36))"
        }
        return (NSTemporaryDirectory() as NSString).appendingPathComponent(PackageInfo.name).appending("/\(suffix)")
    }()

    private static let cleanupRegistered: Void = {
        atexit {
            try? FsUtil.rmSync(Temp.globalTempDir, force: true)
        }
    }()

    public static func getTempDir() -> String {
        _ = cleanupRegistered
        return globalTempDir
    }

    public static func setTempDir(_ globalTempDir: String) {
        _ = cleanupRegistered
        self.globalTempDir = globalTempDir
    }
}
