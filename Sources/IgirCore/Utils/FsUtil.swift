import Foundation

public enum MoveResult: Sendable {
    case copied
    case renamed
}

public enum WalkMode: Sendable {
    case files
    case directories
}

public typealias FsWalkCallback = @Sendable (Int) -> Void

public struct IgirFileStat: Sendable {
    public let size: Int64
    public let inode: UInt64
    public let nlink: Int
    public let isDirectory: Bool
    public let isRegularFile: Bool
    public let isSymbolicLink: Bool
    public let mode: UInt16
    public let atimeS: Int
    public let mtimeS: Int
    public let ctimeS: Int
    public let birthtimeS: Int
}

/// Filesystem helpers built on FileManager and Foundation path APIs.
public enum FsUtil {
    private static let sizeReadableSuffixes = ["", "K", "M", "G", "T", "P", "E", "Z", "Y"]

    private static let junkNames: Set<String> = [
        ".DS_Store", "Thumbs.db", "desktop.ini", ".git", ".svn", ".hg",
        ".Trash", ".Trash-1000", "__MACOSX", ".AppleDouble", ".LSOverride",
    ]

    public static func isNotJunk(_ name: String) -> Bool {
        let base = (name as NSString).lastPathComponent
        if base.hasPrefix(".") && base != "." && base != ".." { return false }
        return !junkNames.contains(base)
    }

    public static func canHardlink(dirPath: String) async -> Bool {
        do {
            let source = try await mktemp(prefix: (dirPath as NSString).appendingPathComponent("source"))
            try await touch(source)
            let target = try await mktemp(prefix: (dirPath as NSString).appendingPathComponent("target"))
            try await hardlink(target: source, link: target)
            let result = await exists(target)
            try? await rm(target, force: true)
            try? await rm(source, force: true)
            return result
        } catch {
            return false
        }
    }

    public static func canSymlink(dirPath: String) async -> Bool {
        do {
            let source = try await mktemp(prefix: (dirPath as NSString).appendingPathComponent("source"))
            try await touch(source)
            let target = try await mktemp(prefix: (dirPath as NSString).appendingPathComponent("target"))
            try await symlink(target: source, link: target)
            let result = await exists(target)
            try? await rm(target, force: true)
            try? await rm(source, force: true)
            return result
        } catch {
            return false
        }
    }

    public static func copyDir(src: String, dest: String) async throws {
        try await mkdir(dest, recursive: true)
        let entries = try FileManager.default.contentsOfDirectory(atPath: src)
        for entry in entries {
            let srcPath = (src as NSString).appendingPathComponent(entry)
            let destPath = (dest as NSString).appendingPathComponent(entry)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: srcPath, isDirectory: &isDir), isDir.boolValue {
                try await copyDir(src: srcPath, dest: destPath)
            } else {
                try await copyFile(src: srcPath, dest: destPath)
            }
        }
    }

    public static func copyFile(
        src: String,
        dest: String,
        callback: FsReadCallback? = nil
    ) async throws {
        guard await exists(src) else {
            throw IgirException("can't copy nonexistent file '\(src)' to '\(dest)'")
        }
        let destDir = (dest as NSString).deletingLastPathComponent
        guard await exists(destDir) else {
            throw IgirException("can't copy '\(src)' to nonexistent directory '\(destDir)'")
        }

        let didDestPreviouslyExist = await exists(dest)
        if didDestPreviouslyExist {
            try await rm(dest, force: true)
        }

        if let callback {
            try await FsReadPipeline.copy(from: URL(fileURLWithPath: src), to: URL(fileURLWithPath: dest), callback: callback)
        } else {
            try FileManager.default.copyItem(atPath: src, toPath: dest)
        }

        let stat = try await stat(dest)
        let chmodOwnerWrite: UInt16 = 0o222
        if stat.mode & chmodOwnerWrite == 0 {
            try FileManager.default.setAttributes([.posixPermissions: stat.mode | chmodOwnerWrite], ofItemAtPath: dest)
        }

        if didDestPreviouslyExist {
            try await touch(dest)
        }
    }

    public static func dirs(_ dirPath: String) async -> [String] {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: dirPath) else { return [] }
        var result: [String] = []
        for entry in entries where isNotJunk(entry) {
            let filePath = (dirPath as NSString).appendingPathComponent(entry)
            if await isDirectory(filePath) {
                result.append(filePath)
            }
        }
        return result
    }

    public static func exists(_ pathLike: String) async -> Bool {
        FileManager.default.fileExists(atPath: pathLike)
    }

    public static func existsSync(_ pathLike: String) -> Bool {
        FileManager.default.fileExists(atPath: pathLike)
    }

    public static func hardlink(target: String, link: String) async throws {
        let targetResolved = URL(fileURLWithPath: target).standardizedFileURL.path
        guard await exists(targetResolved) else {
            throw IgirException("can't link nonexistent file '\(targetResolved)' to '\(link)'")
        }
        let linkDir = (link as NSString).deletingLastPathComponent
        guard await exists(linkDir) else {
            throw IgirException("can't link '\(targetResolved)' to nonexistent directory '\(linkDir)'")
        }

        try? await rm(link, force: true)
        do {
            try FileManager.default.linkItem(atPath: targetResolved, toPath: link)
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(EXDEV) {
            throw IgirException("can't hard link files on different drives: \(error)")
        }
    }

    public static func inode(_ pathLike: String) async throws -> UInt64 {
        try await stat(pathLike).inode
    }

    public static func isDirectory(_ pathLike: String) async -> Bool {
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: pathLike)
            if attrs[.type] as? FileAttributeType == .typeSymbolicLink {
                let link = try await readlinkResolved(link: pathLike)
                return await isDirectory(link)
            }
            return attrs[.type] as? FileAttributeType == .typeDirectory
        } catch {
            return false
        }
    }

    public static func isDirectorySync(_ pathLike: String) -> Bool {
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: pathLike)
            if attrs[.type] as? FileAttributeType == .typeSymbolicLink {
                let link = try readlinkResolvedSync(link: pathLike)
                return isDirectorySync(link)
            }
            return attrs[.type] as? FileAttributeType == .typeDirectory
        } catch {
            return false
        }
    }

    public static func isExecutable(_ pathLike: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: pathLike)
    }

    public static func isFile(_ pathLike: String) async -> Bool {
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: pathLike)
            if attrs[.type] as? FileAttributeType == .typeSymbolicLink {
                let link = try await readlinkResolved(link: pathLike)
                return await isFile(link)
            }
            return attrs[.type] as? FileAttributeType == .typeRegular
        } catch {
            return false
        }
    }

    public static func isHardlink(_ pathLike: String) async -> Bool {
        do {
            return try await stat(pathLike).nlink > 1
        } catch {
            return false
        }
    }

    public static func isSamba(_ filePath: String) -> Bool {
        let resolvedPath = URL(fileURLWithPath: filePath).standardizedFileURL.path
        if resolvedPath == devNullPath { return false }
        let lower = filePath.lowercased()
        return filePath.hasPrefix("\\\\")
            || lower.hasPrefix("smb://")
            || lower.hasPrefix("/mnt/smb/")
    }

    public static func isSymlink(_ pathLike: String) async -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: pathLike)[.type] as? FileAttributeType == .typeSymbolicLink) ?? false
    }

    public static func isSymlinkSync(_ pathLike: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: pathLike)[.type] as? FileAttributeType == .typeSymbolicLink) ?? false
    }

    public static func isWritable(_ filePath: String) async -> Bool {
        let didExist = await exists(filePath)
        do {
            try await touch(filePath)
            if !didExist { try? await rm(filePath, force: true) }
            return true
        } catch {
            if !didExist { try? await rm(filePath, force: true) }
            return false
        }
    }

    public static func makeLegal(_ filePath: String, pathSep: String = "/") -> String {
        var result = filePath
            .replacingOccurrences(of: ":", with: ";")
            .replacingOccurrences(of: #"[<>:"|?*]"#, with: "_", options: .regularExpression)
            // Avoid regex replacement templates: a lone "\\" in `with:` is eaten by Foundation.
            .replacingOccurrences(of: "/", with: pathSep)
            .replacingOccurrences(of: "\\", with: pathSep)

        // Restore Windows drive letter: "c;\" → "C:\"
        if pathSep == "\\",
           result.count >= 3,
           result[result.startIndex].isLetter {
            let second = result.index(after: result.startIndex)
            let third = result.index(after: second)
            if result[second] == ";", result[third] == "\\" {
                let drive = result[result.startIndex].uppercased()
                result.replaceSubrange(result.startIndex..<third, with: "\(drive):")
            }
        }
        return result
    }

    public static func mkdir(_ pathLike: String, recursive: Bool = false) async throws {
        try FileManager.default.createDirectory(atPath: pathLike, withIntermediateDirectories: recursive)
    }

    public static func mkdtemp(rootDir: String) async throws -> String {
        let rootDirProcessed = rootDir.replacingOccurrences(of: #"[/\\]+$"#, with: "", options: .regularExpression) + "/"
        do {
            try await mkdir(rootDirProcessed, recursive: true)
            return try FileManager.default.url(
                for: .itemReplacementDirectory,
                in: .userDomainMask,
                appropriateFor: URL(fileURLWithPath: rootDirProcessed, isDirectory: true),
                create: true
            ).path
        } catch {
            let backupDir = (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent("tmp") + "/"
            try await mkdir(backupDir, recursive: true)
            return try FileManager.default.url(
                for: .itemReplacementDirectory,
                in: .userDomainMask,
                appropriateFor: URL(fileURLWithPath: backupDir, isDirectory: true),
                create: true
            ).path
        }
    }

    public static func mktemp(prefix: String) async throws -> String {
        for _ in 0..<10 {
            let randomExtension = String(UInt32.random(in: 0..<UInt32.max), radix: 36)
            let trimmed = prefix.replacingOccurrences(of: #"\.+$"#, with: "", options: .regularExpression)
            let filePath = "\(trimmed).\(randomExtension)"
            if !(await exists(filePath)) {
                return filePath
            }
        }
        throw IgirException("failed to generate non-existent temp file")
    }

    public static func mv(
        oldPath: String,
        newPath: String,
        callback: FsReadCallback? = nil
    ) async throws -> MoveResult {
        do {
            try FileManager.default.moveItem(atPath: oldPath, toPath: newPath)
            return .renamed
        } catch let error as NSError {
            if error.domain == NSPOSIXErrorDomain && error.code == Int(EXDEV) {
                try await copyFile(src: oldPath, dest: newPath, callback: callback)
                try await rm(oldPath, force: true)
                return .copied
            }
            do {
                try await rm(newPath)
                return try await mv(oldPath: oldPath, newPath: newPath, callback: callback)
            } catch {
                throw error
            }
        }
    }

    public static func readFile(_ pathLike: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: pathLike))
    }

    public static func readlink(_ pathLike: String) async throws -> String {
        guard await isSymlink(pathLike) else {
            throw IgirException("can't readlink of non-symlink: \(pathLike)")
        }
        return try FileManager.default.destinationOfSymbolicLink(atPath: pathLike)
    }

    public static func readlinkSync(_ pathLike: String) throws -> String {
        guard isSymlinkSync(pathLike) else {
            throw IgirException("can't readlink of non-symlink: \(pathLike)")
        }
        return try FileManager.default.destinationOfSymbolicLink(atPath: pathLike)
    }

    public static func readlinkResolved(link: String) async throws -> String {
        let source = try await readlink(link)
        if (source as NSString).isAbsolutePath { return source }
        return (link as NSString).deletingLastPathComponent.appending("/\(source)")
    }

    public static func readlinkResolvedSync(link: String) throws -> String {
        let source = try readlinkSync(link)
        if (source as NSString).isAbsolutePath { return source }
        return (link as NSString).deletingLastPathComponent.appending("/\(source)")
    }

    public static func realpath(_ pathLike: String) async throws -> String {
        guard await exists(pathLike) else {
            throw IgirException("can't get realpath of non-existent path: \(pathLike)")
        }
        return URL(fileURLWithPath: pathLike).standardizedFileURL.resolvingSymlinksInPath().path
    }

    public static func reflink(src: String, dest: String) async throws {
        guard await exists(src) else {
            throw IgirException("can't copy nonexistent file '\(src)' to '\(dest)'")
        }
        let destDir = (dest as NSString).deletingLastPathComponent
        guard await exists(destDir) else {
            throw IgirException("can't copy '\(src)' to nonexistent directory '\(destDir)'")
        }

        let didDestPreviouslyExist = await exists(dest)

        #if os(macOS)
        let srcURL = URL(fileURLWithPath: src)
        let destURL = URL(fileURLWithPath: dest)
        do {
            try FileManager.default.copyItem(at: srcURL, to: destURL)
        } catch {
            throw IgirException("reflinks are not supported on this filesystem")
        }
        #else
        do {
            try FileManager.default.copyItem(atPath: src, toPath: dest)
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOTSUP) {
            throw IgirException("reflinks are not supported on this filesystem")
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(EXDEV) {
            throw IgirException("reflinks are not supported across filesystems")
        }
        #endif

        let stat = try await stat(dest)
        let chmodOwnerWrite: UInt16 = 0o222
        if stat.mode & chmodOwnerWrite == 0 {
            try FileManager.default.setAttributes([.posixPermissions: stat.mode | chmodOwnerWrite], ofItemAtPath: dest)
        }

        if didDestPreviouslyExist {
            try await touch(dest)
        }
    }

    public static func rm(_ pathLike: String, force: Bool = false, recursive: Bool = true) async throws {
        if pathLike == devNullPath { return }
        guard await exists(pathLike) else {
            if force { return }
            throw IgirException("can't rm, path doesn't exist: \(pathLike)")
        }
        if await isDirectory(pathLike) {
            try FileManager.default.removeItem(atPath: pathLike)
        } else {
            try FileManager.default.removeItem(atPath: pathLike)
        }
    }

    public static func rmSync(_ pathLike: String, force: Bool = false) throws {
        if pathLike == devNullPath { return }
        guard existsSync(pathLike) else {
            if force { return }
            throw IgirException("can't rmSync, path doesn't exist: \(pathLike)")
        }
        try FileManager.default.removeItem(atPath: pathLike)
    }

    public static func size(_ pathLike: String) async -> Int64 {
        (try? await stat(pathLike).size) ?? 0
    }

    public static func sizeReadable(_ bytes: Int64) -> String {
        #if os(macOS)
        let k = 1000
        #else
        let k = 1024
        #endif
        let i = bytes == 0 ? 0 : Int(floor(log(Double(bytes)) / log(Double(k))))
        let bytesDivided = Double(bytes) / pow(Double(k), Double(i))
        if bytesDivided.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(bytesDivided))\(sizeReadableSuffixes[i])\(i > 0 && k == 1024 ? "i" : "")B"
        }
        var fractionDigits = 1
        if bytesDivided == 0 {
            fractionDigits = 0
        } else if bytesDivided < 10 {
            fractionDigits = 2
        } else if bytesDivided >= 100 {
            fractionDigits = 0
        }
        return String(format: "%.\(fractionDigits)f\(sizeReadableSuffixes[i])\(i > 0 && k == 1024 ? "i" : "")B", bytesDivided)
    }

    public static func symlink(target: String, link: String) async throws {
        let targetAbsolute = (target as NSString).isAbsolutePath
            ? target
            : ((link as NSString).deletingLastPathComponent as NSString).appendingPathComponent(target)
        guard await exists(targetAbsolute) else {
            throw IgirException("can't link nonexistent file '\(targetAbsolute)' to '\(link)'")
        }
        let linkDir = (link as NSString).deletingLastPathComponent
        guard await exists(linkDir) else {
            throw IgirException("can't link '\(targetAbsolute)' to nonexistent directory '\(linkDir)'")
        }
        try? await rm(link, force: true)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
    }

    public static func symlinkRelativePath(target: String, link: String) async throws -> String {
        let realTarget = try await realpath(target)
        let realLink = ((try await realpath((link as NSString).deletingLastPathComponent)) as NSString)
            .appendingPathComponent((link as NSString).lastPathComponent)
        return PathUtil.relative(from: (realLink as NSString).deletingLastPathComponent, to: realTarget)
    }

    public static func stat(_ pathLike: String) async throws -> IgirFileStat {
        try statSync(pathLike)
    }

    public static func statSync(_ pathLike: String) throws -> IgirFileStat {
        let attrs = try FileManager.default.attributesOfItem(atPath: pathLike)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let modificationDate = attrs[.modificationDate] as? Date ?? Date()
        let creationDate = attrs[.creationDate] as? Date ?? Date()
        let accessDate = modificationDate
        let type = attrs[.type] as? FileAttributeType
        var inode: UInt64 = 0
        var nlink = 1
        var mode: UInt16 = 0o666
        #if os(Linux) || os(macOS)
        var fileStat = posixStat()
        if posixLstat(pathLike, &fileStat) == 0 {
            inode = UInt64(fileStat.st_ino)
            nlink = Int(fileStat.st_nlink)
            mode = UInt16(fileStat.st_mode & 0o777)
        }
        #endif
        return IgirFileStat(
            size: size,
            inode: inode,
            nlink: nlink,
            isDirectory: type == .typeDirectory,
            isRegularFile: type == .typeRegular,
            isSymbolicLink: type == .typeSymbolicLink,
            mode: mode,
            atimeS: Int(accessDate.timeIntervalSince1970),
            mtimeS: Int(modificationDate.timeIntervalSince1970),
            ctimeS: Int(modificationDate.timeIntervalSince1970),
            birthtimeS: Int(creationDate.timeIntervalSince1970)
        )
    }

    public static func touch(_ filePath: String) async throws {
        let dirname = (filePath as NSString).deletingLastPathComponent
        if !(await exists(dirname)) {
            try await mkdir(dirname, recursive: true)
        }
        if !(await exists(filePath)) {
            FileManager.default.createFile(atPath: filePath, contents: nil)
        }
        let now = Date()
        try FileManager.default.setAttributes([.modificationDate: now, .creationDate: now], ofItemAtPath: filePath)
    }

    public static func walk(
        _ pathLike: String,
        walkMode: WalkMode,
        callback: FsWalkCallback? = nil
    ) async -> [String] {
        var output: [String] = []
        let entries: [String]
        do {
            entries = try FileManager.default.contentsOfDirectory(atPath: pathLike).filter { isNotJunk($0) }
        } catch {
            return []
        }

        var entryIsDirectory: [Bool] = []
        for entry in entries {
            let fullPath = (pathLike as NSString).appendingPathComponent(entry)
            entryIsDirectory.append(await isDirectory(fullPath))
        }

        let directories = entries.enumerated().compactMap { idx, entry in
            entryIsDirectory[idx] ? (pathLike as NSString).appendingPathComponent(entry) : nil
        }

        for directory in directories {
            let subPaths = await walk(directory, walkMode: walkMode)
            callback?(subPaths.count)
            if walkMode == .directories {
                output.append(directory)
            }
            output.append(contentsOf: subPaths)
        }

        if walkMode == .files {
            let files = entries.enumerated().compactMap { idx, entry in
                !entryIsDirectory[idx] ? (pathLike as NSString).appendingPathComponent(entry) : nil
            }
            callback?(files.count)
            output.append(contentsOf: files)
        }

        return output
    }

    public static func writeFile(_ filePath: String, data: Data) throws {
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
    }

    public static func writeFile(_ filePath: String, data: String) throws {
        try data.write(toFile: filePath, atomically: true, encoding: .utf8)
    }

    private static var devNullPath: String {
        #if os(Windows)
        "NUL"
        #else
        "/dev/null"
        #endif
    }
}

private enum PathUtil {
    static func relative(from: String, to: String) -> String {
        URL(fileURLWithPath: to).path.replacingOccurrences(of: URL(fileURLWithPath: from).path + "/", with: "")
    }
}

#if os(Linux)
import Glibc
private typealias PosixStat = Glibc.stat
private func posixStat() -> PosixStat { PosixStat() }
private func posixLstat(_ path: String, _ buf: UnsafeMutablePointer<PosixStat>) -> Int32 {
    Glibc.lstat(path, buf)
}
#elseif os(macOS)
import Darwin
private typealias PosixStat = Darwin.stat
private func posixStat() -> PosixStat { PosixStat() }
private func posixLstat(_ path: String, _ buf: UnsafeMutablePointer<PosixStat>) -> Int32 {
    Darwin.lstat(path, buf)
}
#endif
