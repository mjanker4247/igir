#!/usr/bin/env python3
"""Convert igir TypeScript sources to Swift module files."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

FILES: list[tuple[str, str, str | None]] = [
    ("src/modules/dats/datScanner.ts", "Sources/Igir/Modules/Dats/DatScanner.swift", "DatScanner"),
    ("src/modules/dats/datMergerSplitter.ts", "Sources/Igir/Modules/Dats/DatMergerSplitter.swift", "DatMergerSplitter"),
    ("src/modules/dats/datCombiner.ts", "Sources/Igir/Modules/Dats/DatCombiner.swift", "DatCombiner"),
    ("src/modules/dats/datGameInferrer.ts", "Sources/Igir/Modules/Dats/DatGameInferrer.swift", "DatGameInferrer"),
    ("src/modules/dats/datPreferer.ts", "Sources/Igir/Modules/Dats/DatPreferer.swift", "DatPreferer"),
    ("src/modules/dats/datDiscMerger.ts", "Sources/Igir/Modules/Dats/DatDiscMerger.swift", "DatDiscMerger"),
    ("src/modules/dats/datFilter.ts", "Sources/Igir/Modules/Dats/DatFilter.swift", "DatFilter"),
    ("src/modules/dats/datParentInferrer.ts", "Sources/Igir/Modules/Dats/DatParentInferrer.swift", "DatParentInferrer"),
    ("src/modules/dats/parsers/cmProParser.ts", "Sources/Igir/Modules/Dats/Parsers/CmProParser.swift", "CmProParser"),
    ("src/modules/roms/romScanner.ts", "Sources/Igir/Modules/Roms/RomScanner.swift", "RomScanner"),
    ("src/modules/roms/romHeaderProcessor.ts", "Sources/Igir/Modules/Roms/RomHeaderProcessor.swift", "RomHeaderProcessor"),
    ("src/modules/roms/romTrimProcessor.ts", "Sources/Igir/Modules/Roms/RomTrimProcessor.swift", "RomTrimProcessor"),
    ("src/modules/roms/romIndexer.ts", "Sources/Igir/Modules/Roms/RomIndexer.swift", "RomIndexer"),
    ("src/modules/cleaners/directoryCleaner.ts", "Sources/Igir/Modules/Cleaners/DirectoryCleaner.swift", "DirectoryCleaner"),
    ("src/modules/cleaners/inputSubdirectoriesDeleter.ts", "Sources/Igir/Modules/Cleaners/InputSubdirectoriesDeleter.swift", "InputSubdirectoriesDeleter"),
    ("src/modules/cleaners/movedRomDeleter.ts", "Sources/Igir/Modules/Cleaners/MovedRomDeleter.swift", "MovedRomDeleter"),
    ("src/modules/candidates/candidateGenerator.ts", "Sources/Igir/Modules/Candidates/CandidateGenerator.swift", "CandidateGenerator"),
    ("src/modules/candidates/candidateWriter.ts", "Sources/Igir/Modules/Candidates/CandidateWriter.swift", "CandidateWriter"),
    ("src/modules/candidates/candidatePatchGenerator.ts", "Sources/Igir/Modules/Candidates/CandidatePatchGenerator.swift", "CandidatePatchGenerator"),
    ("src/modules/candidates/candidateValidator.ts", "Sources/Igir/Modules/Candidates/CandidateValidator.swift", "CandidateValidator"),
    ("src/modules/candidates/candidateExtensionCorrector.ts", "Sources/Igir/Modules/Candidates/CandidateExtensionCorrector.swift", "CandidateExtensionCorrector"),
    ("src/modules/candidates/candidateArchiveFileHasher.ts", "Sources/Igir/Modules/Candidates/CandidateArchiveFileHasher.swift", "CandidateArchiveFileHasher"),
    ("src/modules/candidates/candidatePostProcessor.ts", "Sources/Igir/Modules/Candidates/CandidatePostProcessor.swift", "CandidatePostProcessor"),
    ("src/modules/candidates/candidateMergeSplitValidator.ts", "Sources/Igir/Modules/Candidates/CandidateMergeSplitValidator.swift", "CandidateMergeSplitValidator"),
    ("src/modules/candidates/candidateCombiner.ts", "Sources/Igir/Modules/Candidates/CandidateCombiner.swift", "CandidateCombiner"),
    ("src/modules/candidates/utils/outputFactory.ts", "Sources/Igir/Modules/Candidates/Utils/OutputFactory.swift", "OutputFactory"),
    ("src/modules/patchScanner.ts", "Sources/Igir/Modules/PatchScanner.swift", "PatchScanner"),
    ("src/modules/statusGenerator.ts", "Sources/Igir/Modules/StatusGenerator.swift", "StatusGenerator"),
    ("src/modules/updateChecker.ts", "Sources/Igir/Modules/UpdateChecker.swift", "UpdateChecker"),
    ("src/modules/endOfLifeChecker.ts", "Sources/Igir/Modules/EndOfLifeChecker.swift", "EndOfLifeChecker"),
    ("src/modules/dir2DatCreator.ts", "Sources/Igir/Modules/Dir2DatCreator.swift", "Dir2DatCreator"),
    ("src/modules/fixdatCreator.ts", "Sources/Igir/Modules/FixdatCreator.swift", "FixdatCreator"),
    ("src/modules/playlistCreator.ts", "Sources/Igir/Modules/PlaylistCreator.swift", "PlaylistCreator"),
    ("src/modules/reportGenerator.ts", "Sources/Igir/Modules/ReportGenerator.swift", "ReportGenerator"),
    ("src/modules/argumentsParser.ts", "Sources/Igir/Modules/ArgumentsParser.swift", "ArgumentsParser"),
    ("src/igir.ts", "Sources/Igir/Igir.swift", "Igir"),
]

RENAMES = {
    "DATScanner": "DatScanner", "DATMergerSplitter": "DatMergerSplitter", "DATCombiner": "DatCombiner",
    "DATGameInferrer": "DatGameInferrer", "DATPreferer": "DatPreferer", "DATDiscMerger": "DatDiscMerger",
    "DATFilter": "DatFilter", "DATParentInferrer": "DatParentInferrer", "CMProParser": "CmProParser",
    "ROMScanner": "RomScanner", "ROMHeaderProcessor": "RomHeaderProcessor", "ROMTrimProcessor": "RomTrimProcessor",
    "ROMIndexer": "RomIndexer", "MovedROMDeleter": "MovedRomDeleter", "ROM": "ROM", "DAT": "DAT",
    "Package.NAME": "PackageInfo.name", "Package.VERSION": "PackageInfo.version",
    "Package.HOMEPAGE": "PackageInfo.homepage", "Defaults.": "Defaults.",
    "logger.": "Logger.shared.", "ChecksumBitmask.": "ChecksumBitmask.",
    "ProgressBarSymbol.": "ProgressBarSymbol.", "MergeMode.": "MergeMode.",
    "LinkMode.": "LinkMode.", "ZipFormat.": "ZipFormat.", "InputChecksumArchivesMode.": "InputChecksumArchivesMode.",
    "TrimScanFiles.": "TrimScanFilesMode.", "MoveDeleteDirs.": "MoveDeleteDirsMode.",
    "PreferRevision.": "PreferRevision.", "PreferFiletype.": "PreferFiletype.",
    "PlaylistMode.": "PlaylistMode.", "GameSubdirMode.": "GameSubdirMode.",
    "FixExtension.": "FixExtensionMode.", "CacheMode.": "CacheMode.",
    "ValidationResult.": "ValidationResult.", "GameStatus.": "GameStatus.",
    "WalkMode.": "WalkMode.", "MoveResult.": "MoveResult.",
    "process.platform": "ProcessInfo.processInfo.operatingSystemVersionString",
    "process.cwd()": "FileManager.default.currentDirectoryPath",
    "os.homedir()": "FileManager.default.homeDirectoryForCurrentUser.path",
    "os.tmpdir()": "NSTemporaryDirectory()",
    "path.join": "NSStringPath.join", "path.dirname": "NSStringPath.dirname",
    "path.basename": "NSStringPath.basename", "path.resolve": "NSStringPath.resolve",
    "path.parse": "NSStringPath.parse", "path.sep": "NSStringPath.sep",
    "path.format": "NSStringPath.format",
    "child_process.spawn": "ExternalProcess.spawn",
    "async.mapLimit": "AsyncUtil.mapLimit", "async.eachLimit": "AsyncUtil.eachLimit",
    "async.filterLimit": "AsyncUtil.filterLimit", "Promise.all": "AsyncUtil.all",
    "Promise.resolve": "AsyncUtil.resolve", "IntlUtil.": "IntlUtil.",
    "ArrayUtil.": "ArrayUtil.", "FsUtil.": "FsUtil.", "BufferUtil.": "BufferUtil.",
    "DateUtil.": "DateUtil.", "URLUtil.": "URLUtil.", "ConsoleUtil.": "ConsoleUtil.",
    "FileFactory.": "FileFactory.", "PatchFactory.": "PatchFactory.",
    "OutputFactory.": "OutputFactory.", "GameGrouper.": "GameGrouper.",
    "Temp.setTempDir": "Temp.setTempDir", "Temp.getTempDir": "Temp.getTempDir",
    "Timer.cancelAll": "Timer.cancelAll", "Timer.setTimeout": "Timer.setTimeout",
    "isNotJunk": "FsUtil.isNotJunk", "instanceof": "is",
    "undefined": "nil", "null": "nil", "=== ": "== ", "!== ": "!= ",
    "this.": "self.", "this": "self", "constructor(": "init(",
    "export default class": "public class", "export default abstract class": "public class",
    "export interface": "public struct", "export type": "public typealias",
    "private readonly": "private let", "protected readonly": "protected let",
    "public readonly": "public let", "private static readonly": "private static let",
    "protected static readonly": "protected static let",
    "throw new IgirException": "throw IgirException",
    "throw new Error": "throw IgirException",
    "new Map<": "[String: ", "new Set<": "Set<", "new RegExp(": "try! NSRegularExpression(pattern: ",
    ".length": ".count", ".at(-1)": ".last", ".at(0)": ".first",
    ".toSorted(": ".sorted(by: ", ".flatMap(": ".flatMap(", ".flat(": ".flatMap { $0 }",
    ".reduce(ArrayUtil.reduceUnique(), [])": ".reduce(into: []) { r, v in if !r.contains(v) { r.append(v) } }",
    "satisfies": "// satisfies",
    "ZArchive": "ZArchive", "MovedROMDeleter": "MovedRomDeleter",
}


def convert_body(text: str) -> str:
    # strip imports and eslint
    lines = []
    for line in text.splitlines():
        if re.match(r"^import\s", line):
            continue
        if "eslint" in line:
            continue
        lines.append(line)
    text = "\n".join(lines)

    # jsdoc
    text = re.sub(r"/\*\*(.*?)\*/", lambda m: "\n".join(
        f"    /// {l}" if l.strip() else "    ///" for l in m.group(1).strip().splitlines()
    ), text, flags=re.DOTALL)

    # class/export
    text = re.sub(r"export default abstract class (\w+)", r"public class \1", text)
    text = re.sub(r"export default class (\w+)", r"public class \1", text)
    text = re.sub(r"export default \{", "public enum GameGrouperStub {", text)

    # async methods
    text = re.sub(
        r"(\n\s+)(async\s+)?(\w+)\s*\(",
        lambda m: f"{m.group(1)}func {m.group(3)}(" if m.group(3) not in ("if", "for", "while", "switch", "catch", "func") else m.group(0),
        text,
    )
    text = re.sub(r"\)\s*:\s*Promise<([^>]+)>\s*\{", r") async throws -> \1 {", text)
    text = re.sub(r"\)\s*:\s*Promise<void>\s*\{", r") async throws {", text)

    # types
    text = re.sub(r": string\b", ": String", text)
    text = re.sub(r": number\b", ": Int", text)
    text = re.sub(r": boolean\b", ": Bool", text)
    text = re.sub(r": void\b", "", text)
    text = re.sub(r"\bconst\b", "let", text)

    for old, new in sorted(RENAMES.items(), key=lambda x: -len(x[0])):
        text = text.replace(old, new)

    text = re.sub(r"\bnew\s+(\w+)\(", r"\1(", text)
    text = re.sub(r"(\w+)\s+instanceof\s+(\w+)", r"\1 is \2", text)

    return text


def migrate(ts_rel: str, swift_rel: str, class_name: str | None) -> None:
    ts_path = ROOT / ts_rel
    swift_path = ROOT / swift_rel
    swift_path.parent.mkdir(parents=True, exist_ok=True)
    raw = ts_path.read_text(encoding="utf-8")
    converted = convert_body(raw)
    header = f"""import Foundation

// Converted from {ts_rel}

/// NSString path helpers mirroring Node.js `path`.
public enum NSStringPath {{
    public static let sep: String = "/"
    public static func join(_ components: String...) -> String {{
        (components.first ?? "") + components.dropFirst().map {{ "/" + $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }}.joined()
    }}
    public static func dirname(_ p: String) -> String {{ (p as NSString).deletingLastPathComponent }}
    public static func basename(_ p: String) -> String {{ (p as NSString).lastPathComponent }}
    public static func resolve(_ p: String) -> String {{ URL(fileURLWithPath: p).standardizedFileURL.path }}
    public static func parse(_ p: String) -> (dir: String, name: String, ext: String, base: String, root: String) {{
        let url = URL(fileURLWithPath: p)
        let ext = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
        let name = url.deletingPathExtension().lastPathComponent
        return (url.deletingLastPathComponent().path, name, ext, name + ext, "")
    }}
    public static func format(_ parts: (dir: String, name: String, ext: String)) -> String {{
        join(parts.dir, parts.name + parts.ext)
    }}
}}

public enum AsyncUtil {{
    public static func mapLimit<T, U>(_ items: [T], limit: Int, _ fn: @escaping (T) async throws -> U) async throws -> [U] {{
        try await withThrowingTaskGroup(of: (Int, U).self) {{ group in
            var results = Array<U?>(repeating: nil, count: items.count)
            var next = 0
            var active = 0
            while next < items.count || active > 0 {{
                while active < limit && next < items.count {{
                    let idx = next; next += 1; active += 1
                    group.addTask {{
                        let v = try await fn(items[idx])
                        return (idx, v)
                    }}
                }}
                if let (idx, v) = try await group.next() {{ results[idx] = v; active -= 1 }}
            }}
            return results.compactMap {{ $0 }}
        }}
    }}
    public static func eachLimit<T>(_ items: [T], limit: Int, _ fn: @escaping (T) async throws -> Void) async throws {{
        _ = try await mapLimit(items, limit: limit) {{ try await fn($0); return () }}
    }}
    public static func filterLimit<T>(_ items: [T], limit: Int, _ fn: @escaping (T) async throws -> Bool) async throws -> [T] {{
        var out: [T] = []
        for item in items {{ if try await fn(item) {{ out.append(item) }} }}
        return out
    }}
    public static func all<T>(_ promises: [() async throws -> T]) async throws -> [T] {{
        try await withThrowingTaskGroup(of: T.self) {{ g in
            for p in promises {{ g.addTask {{ try await p() }} }}
            var r: [T] = []
            for try await v in g {{ r.append(v) }}
            return r
        }}
    }}
}}

public enum ExternalProcess {{
    public static func spawn(_ path: String, args: [String]) async throws -> String {{
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        try proc.run()
        proc.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }}
}}

"""
    # Only include helpers once - strip if OutputFactory etc
    if swift_path.name not in ("DatScanner.swift", "Igir.swift", "ArgumentsParser.swift"):
        helper = ""
    else:
        helper = header.split("public enum NSStringPath")[0] + "\n"

    swift_path.write_text("import Foundation\n\n// Converted from " + ts_rel + "\n\n" + converted, encoding="utf-8")
    print(swift_path)


def main() -> int:
    for ts, swift, cls in FILES:
        migrate(ts, swift, cls)
    return 0

if __name__ == "__main__":
    sys.exit(main())
