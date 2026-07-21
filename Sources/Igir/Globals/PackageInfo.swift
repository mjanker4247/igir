import Foundation

/// Package metadata hardcoded from package.json at build time.
public enum PackageInfo {
    public static let name = "igir"
    public static let version = "5.4.0"
    public static let description =
        "🕹 A zero-setup ROM collection manager that sorts, filters, extracts or archives, patches, and reports on collections of any size on any OS."
    public static let homepage = "https://igir.io/"
    public static let author = "Christian Emmer"
    public static let license = "GPL-3.0-or-later"
    public static let enginesNode = "^22.22.2 || ^24.15.0 || >=26.0.0"

    public static let keywords: [String] = [
        "1g1r", "analogue-pocket", "anbernic", "batocera", "cmpro", "emulation", "fpga",
        "logiqx", "mame", "mister", "no-intro", "recalbox", "redump", "retroarch",
        "retropie", "roms", "rvzstd", "torrentzip", "tosec",
    ]

    public static let repositoryURL = "https://github.com/emmercm/igir.git"
    public static let bugsURL = "https://github.com/emmercm/igir/issues"
    public static let fundingURL = "https://github.com/sponsors/emmercm"
}
