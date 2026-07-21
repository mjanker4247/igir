#!/usr/bin/env python3
"""Convert igir TypeScript modules to Swift (structural migration)."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

MAPPINGS = [
    ("src/igir.ts", "Sources/Igir/Igir.swift"),
    ("src/modules/module.ts", "Sources/Igir/Modules/Module.swift"),
    ("src/modules/scanner.ts", "Sources/Igir/Modules/Scanner.swift"),
    ("src/modules/argumentsParser.ts", "Sources/Igir/Modules/ArgumentsParser.swift"),
    ("src/modules/statusGenerator.ts", "Sources/Igir/Modules/StatusGenerator.swift"),
    ("src/modules/updateChecker.ts", "Sources/Igir/Modules/UpdateChecker.swift"),
    ("src/modules/endOfLifeChecker.ts", "Sources/Igir/Modules/EndOfLifeChecker.swift"),
    ("src/modules/dir2DatCreator.ts", "Sources/Igir/Modules/Dir2DatCreator.swift"),
    ("src/modules/fixdatCreator.ts", "Sources/Igir/Modules/FixdatCreator.swift"),
    ("src/modules/reportGenerator.ts", "Sources/Igir/Modules/ReportGenerator.swift"),
    ("src/modules/playlistCreator.ts", "Sources/Igir/Modules/PlaylistCreator.swift"),
    ("src/modules/patchScanner.ts", "Sources/Igir/Modules/PatchScanner.swift"),
    ("src/cache/cache.ts", "Sources/Igir/Cache/Cache.swift"),
    ("src/cache/fileCache.ts", "Sources/Igir/Cache/FileCache.swift"),
    ("src/factories/fileFactory.ts", "Sources/Igir/Factories/FileFactory.swift"),
    ("src/factories/patchFactory.ts", "Sources/Igir/Factories/PatchFactory.swift"),
    ("src/modules/dats/datScanner.ts", "Sources/Igir/Modules/Dats/DatScanner.swift"),
    ("src/modules/dats/datMergerSplitter.ts", "Sources/Igir/Modules/Dats/DatMergerSplitter.swift"),
    ("src/modules/dats/datCombiner.ts", "Sources/Igir/Modules/Dats/DatCombiner.swift"),
    ("src/modules/dats/datGameInferrer.ts", "Sources/Igir/Modules/Dats/DatGameInferrer.swift"),
    ("src/modules/dats/datPreferer.ts", "Sources/Igir/Modules/Dats/DatPreferer.swift"),
    ("src/modules/dats/datDiscMerger.ts", "Sources/Igir/Modules/Dats/DatDiscMerger.swift"),
    ("src/modules/dats/datFilter.ts", "Sources/Igir/Modules/Dats/DatFilter.swift"),
    ("src/modules/dats/datParentInferrer.ts", "Sources/Igir/Modules/Dats/DatParentInferrer.swift"),
    ("src/modules/dats/parsers/cmProParser.ts", "Sources/Igir/Modules/Dats/Parsers/CmProParser.swift"),
    ("src/modules/dats/utils/gameGrouper.ts", "Sources/Igir/Modules/Dats/Utils/GameGrouper.swift"),
    ("src/modules/roms/romScanner.ts", "Sources/Igir/Modules/Roms/RomScanner.swift"),
    ("src/modules/roms/romHeaderProcessor.ts", "Sources/Igir/Modules/Roms/RomHeaderProcessor.swift"),
    ("src/modules/roms/romTrimProcessor.ts", "Sources/Igir/Modules/Roms/RomTrimProcessor.swift"),
    ("src/modules/roms/romIndexer.ts", "Sources/Igir/Modules/Roms/RomIndexer.swift"),
    ("src/modules/cleaners/directoryCleaner.ts", "Sources/Igir/Modules/Cleaners/DirectoryCleaner.swift"),
    ("src/modules/cleaners/inputSubdirectoriesDeleter.ts", "Sources/Igir/Modules/Cleaners/InputSubdirectoriesDeleter.swift"),
    ("src/modules/cleaners/movedRomDeleter.ts", "Sources/Igir/Modules/Cleaners/MovedRomDeleter.swift"),
    ("src/modules/candidates/candidateGenerator.ts", "Sources/Igir/Modules/Candidates/CandidateGenerator.swift"),
    ("src/modules/candidates/candidateWriter.ts", "Sources/Igir/Modules/Candidates/CandidateWriter.swift"),
    ("src/modules/candidates/candidatePatchGenerator.ts", "Sources/Igir/Modules/Candidates/CandidatePatchGenerator.swift"),
    ("src/modules/candidates/candidateValidator.ts", "Sources/Igir/Modules/Candidates/CandidateValidator.swift"),
    ("src/modules/candidates/candidateExtensionCorrector.ts", "Sources/Igir/Modules/Candidates/CandidateExtensionCorrector.swift"),
    ("src/modules/candidates/candidateArchiveFileHasher.ts", "Sources/Igir/Modules/Candidates/CandidateArchiveFileHasher.swift"),
    ("src/modules/candidates/candidatePostProcessor.ts", "Sources/Igir/Modules/Candidates/CandidatePostProcessor.swift"),
    ("src/modules/candidates/candidateMergeSplitValidator.ts", "Sources/Igir/Modules/Candidates/CandidateMergeSplitValidator.swift"),
    ("src/modules/candidates/candidateCombiner.ts", "Sources/Igir/Modules/Candidates/CandidateCombiner.swift"),
    ("src/modules/candidates/utils/outputFactory.ts", "Sources/Igir/Modules/Candidates/Utils/OutputFactory.swift"),
]

CLASS_RENAMES = {
    "DATScanner": "DatScanner",
    "DATMergerSplitter": "DatMergerSplitter",
    "DATCombiner": "DatCombiner",
    "DATGameInferrer": "DatGameInferrer",
    "DATPreferer": "DatPreferer",
    "DATDiscMerger": "DatDiscMerger",
    "DATFilter": "DatFilter",
    "DATParentInferrer": "DatParentInferrer",
    "CMProParser": "CmProParser",
    "GameGrouper": "GameGrouper",
    "ROMScanner": "RomScanner",
    "ROMHeaderProcessor": "RomHeaderProcessor",
    "ROMTrimProcessor": "RomTrimProcessor",
    "ROMIndexer": "RomIndexer",
    "MovedROMDeleter": "MovedRomDeleter",
    "Dir2DatCreator": "Dir2DatCreator",
    "FixdatCreator": "FixdatCreator",
}


def strip_imports(text: str) -> str:
    lines = []
    for line in text.splitlines():
        if re.match(r"^import\s", line):
            continue
        lines.append(line)
    return "\n".join(lines)


def convert_ts_to_swift(text: str, class_name: str | None) -> str:
    text = strip_imports(text)

    # Remove eslint/ts comments
    text = re.sub(r"^\s*// eslint.*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"^\s*/\* eslint.*?\*/\s*$", "", text, flags=re.MULTILINE)

    # JSDoc /** ... */ -> /// ...
    def jsdoc(m: re.Match) -> str:
        body = m.group(1).strip()
        return "\n".join(f"/// {ln}" if ln.strip() else "///" for ln in body.splitlines())

    text = re.sub(r"/\*\*(.*?)\*/", jsdoc, text, flags=re.DOTALL)

    # export default class / export default abstract class
    text = re.sub(r"export\s+default\s+abstract\s+class\s+(\w+)", r"public class \1", text)
    text = re.sub(r"export\s+default\s+class\s+(\w+)", r"public class \1", text)
    text = re.sub(r"export\s+default\s+\{", "public enum GameGrouper {", text)
    text = re.sub(r"export\s+default\s+", "public ", text)

    # export interface -> public struct
    text = re.sub(r"export\s+interface\s+(\w+)", r"public struct \1", text)

    # export const/type
    text = re.sub(r"export\s+const\s+(\w+)", r"public enum \1", text)
    text = re.sub(r"export\s+type\s+(\w+)", r"public typealias \1", text)

    # private static readonly -> private static let
    text = re.sub(r"\bprivate\s+static\s+readonly\b", "private static let", text)
    text = re.sub(r"\bprotected\s+static\s+readonly\b", "protected static let", text)
    text = re.sub(r"\bpublic\s+static\s+readonly\b", "public static let", text)
    text = re.sub(r"\bprivate\s+readonly\b", "private let", text)
    text = re.sub(r"\bprotected\s+readonly\b", "protected let", text)
    text = re.sub(r"\bpublic\s+readonly\b", "public let", text)

    # let/const declarations
    text = re.sub(r"\bconst\s+(\w+)", r"let \1", text)

    # Types
    text = re.sub(r"\bstring\s*\|\s*undefined\b", "String?", text)
    text = re.sub(r"\bnumber\s*\|\s*undefined\b", "Int?", text)
    text = re.sub(r"\bboolean\s*\|\s*undefined\b", "Bool?", text)
    text = re.sub(r"\bundefined\b", "nil", text)
    text = re.sub(r"\bnull\b", "nil", text)
    text = re.sub(r":\s*string\b", ": String", text)
    text = re.sub(r":\s*number\b", ": Int", text)
    text = re.sub(r":\s*boolean\b", ": Bool", text)
    text = re.sub(r":\s*void\b", "", text)
    text = re.sub(r"Promise<void>", "Void", text)
    text = re.sub(r"Promise<([^>]+)>", r"\1", text)

    # async methods
    text = re.sub(r"\)\s*:\s*Promise<([^>]+)>\s*\{", r") async throws -> \1 {", text)
    text = re.sub(r"\)\s*:\s*Promise<void>\s*\{", r") async throws {", text)
    text = re.sub(r"async\s+(\w+)\s*\(", r"func \1(", text)

    # sync methods
    text = re.sub(r"^\s+(\w+)\s*\(", r"    func \1(", text, flags=re.MULTILINE)

    # constructor
    text = re.sub(r"\bconstructor\s*\(", "init(", text)

    # operators
    text = text.replace("===", "==").replace("!==", "!=")
    text = text.replace("?.", "?.")

    # instanceof
    text = re.sub(r"(\w+)\s+instanceof\s+(\w+)", r"\1 is \2", text)

    # new X( -> X(
    text = re.sub(r"\bnew\s+(\w+)\(", r"\1(", text)
    text = re.sub(r"\bnew\s+Map<", "[", text)
    text = re.sub(r"\bnew\s+Set<", "Set<", text)
    text = re.sub(r"\bnew\s+RegExp\(", "try! NSRegularExpression(pattern: ", text)

    # .length -> .count
    text = re.sub(r"\.length\b", ".count", text)

    # this. -> self.
    text = re.sub(r"\bthis\.", "self.", text)
    text = re.sub(r"\bthis\b", "self", text)

    # throw new IgirException -> throw IgirException
    text = re.sub(r"throw\s+new\s+IgirException\(", "throw IgirException(", text)
    text = re.sub(r"throw\s+new\s+Error\(", "throw IgirException(", text)

    # satisfies -> (removed, keep as comment)
    text = re.sub(r"\)\s+satisfies\s+[^;{]+", ")", text)

    # as Type casts
    text = re.sub(r"\)\s+as\s+(\w+)", r") as! \1", text)
    text = re.sub(r"\s+as\s+(\w+)", r" as! \1", text)

    # for (const x of -> for x in
    text = re.sub(r"for\s*\(\s*const\s+(\w+)\s+of\s+", r"for \1 in ", text)
    text = re.sub(r"for\s*\(\s*let\s+(\w+)\s+of\s+", r"for \1 in ", text)

    # Array methods partial
    text = text.replace(".flatMap(", ".flatMap(")
    text = text.replace(".flat(", ".flatMap { $0 }")
    text = text.replace(".toSorted(", ".sorted(by: ")
    text = text.replace(".at(-1)", ".last")
    text = text.replace(".at(0)", ".first")

    # logger -> Logger
    text = text.replace("logger.", "Logger.shared.")

    # path module
    text = text.replace("path.join(", "URL(fileURLWithPath: ").replace("path.dirname(", "(URL(fileURLWithPath: ")
    text = text.replace("path.resolve(", "URL(fileURLWithPath: ").replace("path.basename(", "URL(fileURLWithPath: ").replace("path.parse(", "URL(fileURLWithPath: ")
    text = text.replace("path.sep", "String(URL.separator)")

    # process
    text = text.replace("process.platform", "ProcessInfo.processInfo.operatingSystemVersionString")
    text = text.replace("process.cwd()", "FileManager.default.currentDirectoryPath")
    text = text.replace("process.env.NODE_ENV", "ProcessInfo.processInfo.environment[\"NODE_ENV\"]")
    text = text.replace("os.homedir()", "FileManager.default.homeDirectoryForCurrentUser.path")
    text = text.replace("os.tmpdir()", "NSTemporaryDirectory()")

    # Class renames
    for old, new in CLASS_RENAMES.items():
        text = text.replace(old, new)

    # Remove TypeScript-only syntax
    text = re.sub(r"\bsatisfies\b[^;{]+", "", text)
    text = re.sub(r"^\s*type\s+\w+.*$", "", text, flags=re.MULTILINE)

    # Fix double func
    text = re.sub(r"func func ", "func ", text)

    return text


def swift_header(out_path: Path, ts_path: Path) -> str:
    return f"""import Foundation

// Migrated from {ts_path.relative_to(ROOT)}
// NOTE: References Options, DAT, File, ProgressBar, PrefixedLogger, and related types from the Igir module.

"""


def migrate_file(ts_rel: str, swift_rel: str) -> None:
    ts_path = ROOT / ts_rel
    swift_path = ROOT / swift_rel
    swift_path.parent.mkdir(parents=True, exist_ok=True)

    text = ts_path.read_text(encoding="utf-8")
    class_match = re.search(r"export\s+default\s+(?:abstract\s+)?class\s+(\w+)", text)
    class_name = class_match.group(1) if class_match else None

    converted = convert_ts_to_swift(text, class_name)
    swift_path.write_text(swift_header(swift_path, ts_path) + converted, encoding="utf-8")
    print(f"Wrote {swift_path.relative_to(ROOT)}")


def main() -> int:
    for ts_rel, swift_rel in MAPPINGS:
        migrate_file(ts_rel, swift_rel)
    return 0


if __name__ == "__main__":
    sys.exit(main())
