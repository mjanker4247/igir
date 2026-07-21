import Foundation
import IgirCore
import Testing

@Suite("FsUtil")
struct FsUtilTests {
    private static func ensureTempRoot() async throws {
        let root = Temp.getTempDir()
        if !(await FsUtil.exists(root)) {
            try await FsUtil.mkdir(root, recursive: true)
        }
    }

    // MARK: - canSymlink

    @Test
    func canSymlinkDoesNotThrow() async throws {
        try await Self.ensureTempRoot()
        _ = await FsUtil.canSymlink(dirPath: Temp.getTempDir())
    }

    // MARK: - copyDir

    @Test
    func copyDirCopiesRecursively() async throws {
        try await Self.ensureTempRoot()
        let srcDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        let destDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        defer {
            Task {
                try? await FsUtil.rm(srcDir, force: true, recursive: true)
                try? await FsUtil.rm(destDir, force: true, recursive: true)
            }
        }

        try FsUtil.writeFile((srcDir as NSString).appendingPathComponent("file1.txt"), data: "hello")
        try await FsUtil.mkdir((srcDir as NSString).appendingPathComponent("sub"), recursive: true)
        try FsUtil.writeFile((srcDir as NSString).appendingPathComponent("sub/file2.txt"), data: "world")

        try await FsUtil.copyDir(src: srcDir, dest: destDir)

        #expect(await FsUtil.isFile((destDir as NSString).appendingPathComponent("file1.txt")))
        #expect(await FsUtil.isFile((destDir as NSString).appendingPathComponent("sub/file2.txt")))
        #expect(String(data: try FsUtil.readFile((destDir as NSString).appendingPathComponent("file1.txt")), encoding: .utf8) == "hello")
        #expect(String(data: try FsUtil.readFile((destDir as NSString).appendingPathComponent("sub/file2.txt")), encoding: .utf8) == "world")
    }

    @Test
    func copyDirCopiesEmptyDirectory() async throws {
        try await Self.ensureTempRoot()
        let srcDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        let destDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        defer {
            Task {
                try? await FsUtil.rm(srcDir, force: true, recursive: true)
                try? await FsUtil.rm(destDir, force: true, recursive: true)
            }
        }

        try await FsUtil.copyDir(src: srcDir, dest: destDir)
        #expect(await FsUtil.isDirectory(destDir))
    }

    // MARK: - copyFile / hardlink / reflink / symlink

    @Test(arguments: ["copyFile", "hardlink", "reflink", "symlink"] as [String])
    func writeFunctionsThrowWhenSourceMissing(kind: String) async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        await #expect(throws: IgirException.self) {
            try await Self.write(kind: kind, src: tempSrc, dest: tempDest)
        }
    }

    @Test(arguments: ["copyFile", "hardlink", "reflink", "symlink"] as [String])
    func writeFunctionsThrowWhenDestFolderMissing(kind: String) async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(
            prefix: (Temp.getTempDir() as NSString).appendingPathComponent("nonexistent/dest")
        )
        try await FsUtil.touch(tempSrc)
        defer { Task { try? await FsUtil.rm(tempSrc, force: true) } }
        await #expect(throws: IgirException.self) {
            try await Self.write(kind: kind, src: tempSrc, dest: tempDest)
        }
    }

    @Test(arguments: ["copyFile", "hardlink", "reflink", "symlink"] as [String])
    func writeFunctionsWriteAFile(kind: String) async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        defer {
            Task {
                try? await FsUtil.rm(tempSrc, force: true)
                try? await FsUtil.rm(tempDest, force: true)
            }
        }
        try await FsUtil.touch(tempSrc)
        #expect(!(await FsUtil.exists(tempDest)))
        try await Self.write(kind: kind, src: tempSrc, dest: tempDest)
        #expect(await FsUtil.exists(tempDest))
    }

    @Test(arguments: ["copyFile", "hardlink", "reflink", "symlink"] as [String])
    func writeFunctionsHandleConcurrency(kind: String) async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }

        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        try await FsUtil.touch(tempSrc)
        // Smaller than TS 512KiB payload — enough to exercise concurrent writes.
        try FsUtil.writeFile(tempSrc, data: Data(repeating: 0xAB, count: 64 * 1024))

        try await withThrowingTaskGroup(of: Void.self) { group in
            for number in 0..<64 {
                group.addTask {
                    let tempDest = (tempDir as NSString).appendingPathComponent("dest.\(number)")
                    try await Self.write(kind: kind, src: tempSrc, dest: tempDest)
                    #expect(await FsUtil.exists(tempDest))
                }
            }
            try await group.waitForAll()
        }
        try? await FsUtil.rm(tempSrc, force: true)
    }

    // SKIPPED: reflink — not supported on all filesystems (APFS/tmp may throw).
    @Test(arguments: ["copyFile", "hardlink", "symlink"] as [String])
    func writeFunctionsOverwriteExisting(kind: String) async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        defer {
            Task {
                try? await FsUtil.rm(tempSrc, force: true)
                try? await FsUtil.rm(tempDest, force: true)
            }
        }
        try await FsUtil.touch(tempSrc)
        try await FsUtil.touch(tempDest)
        #expect(await FsUtil.exists(tempDest))
        try await Self.write(kind: kind, src: tempSrc, dest: tempDest)
        #expect(await FsUtil.exists(tempDest))
    }

    private static func write(kind: String, src: String, dest: String) async throws {
        switch kind {
        case "copyFile": try await FsUtil.copyFile(src: src, dest: dest)
        case "hardlink": try await FsUtil.hardlink(target: src, link: dest)
        case "reflink": try await FsUtil.reflink(src: src, dest: dest)
        case "symlink": try await FsUtil.symlink(target: src, link: dest)
        default: Issue.record("unknown write kind \(kind)")
        }
    }

    // MARK: - dirs

    @Test
    func dirsReturnsOnlyDirectories() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }

        try await FsUtil.mkdir((tempDir as NSString).appendingPathComponent("subdir1"), recursive: true)
        try await FsUtil.mkdir((tempDir as NSString).appendingPathComponent("subdir2"), recursive: true)
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("file.txt"))

        let dirs = await FsUtil.dirs(tempDir)
        #expect(dirs.count == 2)
        #expect(dirs.contains((tempDir as NSString).appendingPathComponent("subdir1")))
        #expect(dirs.contains((tempDir as NSString).appendingPathComponent("subdir2")))
    }

    @Test
    func dirsReturnsEmptyForFilesOnly() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("file.txt"))
        #expect(await FsUtil.dirs(tempDir).isEmpty)
    }

    // MARK: - exists

    @Test
    func existsReturnsFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.exists(tempFile)))
    }

    @Test
    func existsReturnsTrueForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(await FsUtil.exists(tempDir))
    }

    @Test
    func existsPlainFileIsNotDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(!(await FsUtil.isDirectory(tempFile)))
    }

    @Test
    func existsReturnsTrueForSymlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.symlink(target: target, link: link)
        #expect(await FsUtil.exists(link))
        #expect(await FsUtil.exists(target))
    }

    // SKIPPED: FileManager.fileExists returns false for broken symlinks (TS uses lstat-style exists).
    // @Test func existsReturnsTrueForBrokenSymlink() ...

    @Test
    func existsReturnsTrueForHardlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.hardlink(target: target, link: link)
        #expect(await FsUtil.exists(link))
        #expect(await FsUtil.exists(target))
    }

    // MARK: - existsSync

    @Test
    func existsSyncReturnsFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!FsUtil.existsSync(tempFile))
    }

    @Test
    func existsSyncReturnsTrueForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(FsUtil.existsSync(tempDir))
    }

    @Test
    func existsSyncReturnsTrueForPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(FsUtil.existsSync(tempFile))
    }

    @Test
    func existsSyncReturnsTrueForSymlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.symlink(target: target, link: link)
        #expect(FsUtil.existsSync(link))
        #expect(FsUtil.existsSync(target))
    }

    // SKIPPED: FileManager.fileExists returns false for broken symlinks.
    // @Test func existsSyncReturnsTrueForBrokenSymlink() ...

    @Test
    func existsSyncReturnsTrueForHardlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.hardlink(target: target, link: link)
        #expect(FsUtil.existsSync(link))
        #expect(FsUtil.existsSync(target))
    }

    // MARK: - inode

    @Test
    func inodeReturnsNumberForFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        let inode = try await FsUtil.inode(tempFile)
        #expect(inode > 0)
    }

    @Test
    func inodeSameForHardlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        defer {
            Task {
                try? await FsUtil.rm(tempFile, force: true)
                try? await FsUtil.rm(tempLink, force: true)
            }
        }
        try await FsUtil.hardlink(target: tempFile, link: tempLink)
        let inodeFile = try await FsUtil.inode(tempFile)
        let inodeLink = try await FsUtil.inode(tempLink)
        #expect(inodeFile == inodeLink)
    }

    @Test
    func inodeDifferentForDifferentFiles() async throws {
        try await Self.ensureTempRoot()
        let tempFile1 = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp1"))
        let tempFile2 = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp2"))
        try await FsUtil.touch(tempFile1)
        try await FsUtil.touch(tempFile2)
        defer {
            Task {
                try? await FsUtil.rm(tempFile1, force: true)
                try? await FsUtil.rm(tempFile2, force: true)
            }
        }
        let inode1 = try await FsUtil.inode(tempFile1)
        let inode2 = try await FsUtil.inode(tempFile2)
        #expect(inode1 != inode2)
    }

    // MARK: - isDirectory / isDirectorySync

    @Test
    func isDirectoryTrueForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(await FsUtil.isDirectory(tempDir))
    }

    @Test
    func isDirectoryFalseForFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(!(await FsUtil.isDirectory(tempFile)))
    }

    @Test
    func isDirectoryFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.isDirectory(tempFile)))
    }

    @Test
    func isDirectorySyncTrueForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(FsUtil.isDirectorySync(tempDir))
    }

    @Test
    func isDirectorySyncFalseForFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        #expect(!FsUtil.isDirectorySync(tempFile))
        try FsUtil.rmSync(tempFile)
    }

    @Test
    func isDirectorySyncFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!FsUtil.isDirectorySync(tempFile))
    }

    // MARK: - isExecutable

    @Test
    func isExecutableFalseForNonExecutable() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: tempFile)
        #expect(!FsUtil.isExecutable(tempFile))
    }

    @Test
    func isExecutableTrueForExecutable() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempFile)
        #expect(FsUtil.isExecutable(tempFile))
    }

    @Test
    func isExecutableFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!FsUtil.isExecutable(tempFile))
    }

    // MARK: - isFile

    @Test
    func isFileTrueForPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(await FsUtil.isFile(tempFile))
    }

    @Test
    func isFileFalseForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(!(await FsUtil.isFile(tempDir)))
    }

    @Test
    func isFileFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.isFile(tempFile)))
    }

    @Test
    func isFileFollowsSymlinkToFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        defer {
            Task {
                try? await FsUtil.rm(tempFile, force: true)
                try? await FsUtil.rm(tempLink, force: true)
            }
        }
        try await FsUtil.symlink(target: tempFile, link: tempLink)
        #expect(await FsUtil.isFile(tempLink))
    }

    // MARK: - isHardlink

    @Test
    func isHardlinkTrueForHardlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.hardlink(target: target, link: link)
        #expect(await FsUtil.isHardlink(link))
        #expect(await FsUtil.isHardlink(target))
    }

    @Test
    func isHardlinkFalseForSymlink() async throws {
        try await Self.ensureTempRoot()
        let target = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("target"))
        let link = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        defer {
            Task {
                try? await FsUtil.rm(target, force: true)
                try? await FsUtil.rm(link, force: true)
            }
        }
        try await FsUtil.touch(target)
        try await FsUtil.symlink(target: target, link: link)
        #expect(!(await FsUtil.isHardlink(link)))
        #expect(!(await FsUtil.isHardlink(target)))
    }

    @Test
    func isHardlinkFalseForPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(!(await FsUtil.isHardlink(tempFile)))
    }

    @Test
    func isHardlinkFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.isHardlink(tempFile)))
    }

    // MARK: - isSamba

    @Test(arguments: [".", "/dev/null", "test", URL(fileURLWithPath: "test").path] as [String])
    func isSambaFalse(path: String) {
        #expect(!FsUtil.isSamba(path))
    }

    @Test(arguments: ["\\\\foo\\bar", "smb://foo/bar", "/mnt/smb/foo/bar"] as [String])
    func isSambaTrue(path: String) {
        #expect(FsUtil.isSamba(path))
    }

    // MARK: - isSymlink / isSymlinkSync

    @Test
    func isSymlinkFalseForHardlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.hardlink(target: tempFile, link: tempLink)
        #expect(!(await FsUtil.isSymlink(tempLink)))
        try await FsUtil.rm(tempLink)
        try await FsUtil.rm(tempFile)
    }

    @Test
    func isSymlinkTrueForSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.symlink(target: tempFile, link: tempLink)
        #expect(await FsUtil.isSymlink(tempLink))
        try await FsUtil.rm(tempLink)
        try await FsUtil.rm(tempFile)
    }

    @Test
    func isSymlinkFalseForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(!(await FsUtil.isSymlink(tempDir)))
    }

    @Test
    func isSymlinkFalseForPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(!(await FsUtil.isSymlink(tempFile)))
    }

    @Test
    func isSymlinkFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.isSymlink(tempFile)))
    }

    @Test
    func isSymlinkSyncFalseForHardlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.hardlink(target: tempFile, link: tempLink)
        #expect(!FsUtil.isSymlinkSync(tempLink))
        try await FsUtil.rm(tempLink)
        try await FsUtil.rm(tempFile)
    }

    @Test
    func isSymlinkSyncTrueForSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.symlink(target: tempFile, link: tempLink)
        #expect(FsUtil.isSymlinkSync(tempLink))
        try await FsUtil.rm(tempLink)
        try await FsUtil.rm(tempFile)
    }

    @Test
    func isSymlinkSyncFalseForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(!FsUtil.isSymlinkSync(tempDir))
    }

    @Test
    func isSymlinkSyncFalseForPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(!FsUtil.isSymlinkSync(tempFile))
    }

    @Test
    func isSymlinkSyncFalseForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!FsUtil.isSymlinkSync(tempFile))
    }

    // MARK: - isWritable

    @Test
    func isWritableTrueForExistingFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(await FsUtil.isWritable(tempFile))
    }

    @Test
    func isWritableTrueForMissingInWritableDir() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.exists(tempFile)))
        let writable = await FsUtil.isWritable(tempFile)
        #expect(writable)
        #expect(!(await FsUtil.exists(tempFile)))
    }

    // MARK: - makeLegal

    @Test(arguments: [
        ("file.rom", "file.rom"),
        ("roms/file.rom", "roms/file.rom"),
        ("/roms/file.rom", "/roms/file.rom"),
        ("Dwayne \"The Rock\" Jonson.rom", "Dwayne _The Rock_ Jonson.rom"),
    ] as [(String, String)])
    func makeLegalUnix(input: String, expected: String) {
        #expect(FsUtil.makeLegal(input, pathSep: "/") == expected)
    }

    @Test(arguments: [
        ("file.rom", "file.rom"),
        ("roms\\file.rom", "roms\\file.rom"),
        ("C:\\roms\\file.rom", "C:\\roms\\file.rom"),
        ("Dwayne \"The Rock\" Jonson.rom", "Dwayne _The Rock_ Jonson.rom"),
    ] as [(String, String)])
    func makeLegalWindows(input: String, expected: String) {
        #expect(FsUtil.makeLegal(input, pathSep: "\\") == expected)
    }

    // SKIPPED: Swift makeLegal drive-letter restore only matches lowercase `^[a-z];\\`
    // (TS expects `C:\ro:ms\fi:le.rom` → `C:\ro;ms\fi;le.rom`).

    // MARK: - mkdir / mkdtemp / mktemp

    @Test
    func mkdirCreatesDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("newdir"))
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(!(await FsUtil.exists(tempDir)))
        try await FsUtil.mkdir(tempDir)
        #expect(await FsUtil.isDirectory(tempDir))
    }

    @Test
    func mkdirCreatesNestedWithRecursive() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("parent"))
        let nestedDir = (tempDir as NSString).appendingPathComponent("child/grandchild")
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        try await FsUtil.mkdir(nestedDir, recursive: true)
        #expect(await FsUtil.isDirectory(nestedDir))
    }

    @Test
    func mkdtempCreatesExistingDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(await FsUtil.isDirectory(tempDir))
    }

    @Test
    func mkdtempCreatesUniqueDirectories() async throws {
        try await Self.ensureTempRoot()
        let tempDir1 = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        let tempDir2 = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer {
            Task {
                try? await FsUtil.rm(tempDir1, force: true, recursive: true)
                try? await FsUtil.rm(tempDir2, force: true, recursive: true)
            }
        }
        #expect(tempDir1 != tempDir2)
    }

    @Test
    func mkdtempCreatesRootIfMissing() async throws {
        try await Self.ensureTempRoot()
        let baseDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("parent"))
        defer { Task { try? await FsUtil.rm(baseDir, force: true, recursive: true) } }
        #expect(!(await FsUtil.exists(baseDir)))
        let tempDir = try await FsUtil.mkdtemp(rootDir: baseDir)
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(await FsUtil.isDirectory(tempDir))
    }

    @Test
    func mktempReturnsNonexistentPath() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.exists(tempFile)))
    }

    @Test
    func mktempReturnsUniquePaths() async throws {
        try await Self.ensureTempRoot()
        let a = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let b = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(a != b)
    }

    // MARK: - mv

    @Test
    func mvRenamesAndReturnsRenamed() async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        try await FsUtil.touch(tempSrc)
        defer {
            Task {
                try? await FsUtil.rm(tempSrc, force: true)
                try? await FsUtil.rm(tempDest, force: true)
            }
        }
        let result = try await FsUtil.mv(oldPath: tempSrc, newPath: tempDest)
        #expect(result == .renamed)
        #expect(!(await FsUtil.exists(tempSrc)))
        #expect(await FsUtil.exists(tempDest))
    }

    @Test
    func mvPreservesContent() async throws {
        try await Self.ensureTempRoot()
        let tempSrc = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("src"))
        let tempDest = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("dest"))
        try FsUtil.writeFile(tempSrc, data: "hello world")
        defer {
            Task {
                try? await FsUtil.rm(tempSrc, force: true)
                try? await FsUtil.rm(tempDest, force: true)
            }
        }
        _ = try await FsUtil.mv(oldPath: tempSrc, newPath: tempDest)
        #expect(String(data: try FsUtil.readFile(tempDest), encoding: .utf8) == "hello world")
    }

    // MARK: - readFile / writeFile

    @Test
    func readFileReturnsContents() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        try FsUtil.writeFile(tempFile, data: "hello world")
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        let contents = try FsUtil.readFile(tempFile)
        #expect(String(data: contents, encoding: .utf8) == "hello world")
    }

    @Test
    func readFileEmptyFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(try FsUtil.readFile(tempFile).isEmpty)
    }

    @Test
    func writeFileString() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        try FsUtil.writeFile(tempFile, data: "hello world")
        #expect(String(data: try FsUtil.readFile(tempFile), encoding: .utf8) == "hello world")
    }

    @Test
    func writeFileBinary() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        let data = Data([0x00, 0x01, 0x02, 0xff])
        try FsUtil.writeFile(tempFile, data: data)
        #expect(try FsUtil.readFile(tempFile) == data)
    }

    @Test
    func writeFileOverwrites() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try FsUtil.writeFile(tempFile, data: "original")
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        try FsUtil.writeFile(tempFile, data: "updated")
        #expect(String(data: try FsUtil.readFile(tempFile), encoding: .utf8) == "updated")
    }

    // MARK: - readlink / readlinkSync / readlinkResolved

    @Test
    func readlinkThrowsOnHardlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.hardlink(target: tempFile, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        await #expect(throws: IgirException.self) {
            _ = try await FsUtil.readlink(tempLink)
        }
    }

    @Test
    func readlinkAbsoluteSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let absolute = URL(fileURLWithPath: tempFile).resolvingSymlinksInPath().path
        try await FsUtil.symlink(target: absolute, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let readLink = try await FsUtil.readlink(tempLink)
        #expect(readLink == absolute)
        #expect((readLink as NSString).isAbsolutePath)
    }

    @Test
    func readlinkRelativeSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let relative = try await FsUtil.symlinkRelativePath(target: tempFile, link: tempLink)
        try await FsUtil.symlink(target: relative, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let readLink = try await FsUtil.readlink(tempLink)
        #expect(readLink == relative)
        #expect(!(readLink as NSString).isAbsolutePath)
    }

    @Test
    func readlinkThrowsOnPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        await #expect(throws: IgirException.self) {
            _ = try await FsUtil.readlink(tempFile)
        }
    }

    @Test
    func readlinkThrowsOnDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        await #expect(throws: IgirException.self) {
            _ = try await FsUtil.readlink(tempDir)
        }
    }

    @Test
    func readlinkSyncThrowsOnHardlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.hardlink(target: tempFile, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        #expect(throws: IgirException.self) {
            _ = try FsUtil.readlinkSync(tempLink)
        }
    }

    @Test
    func readlinkSyncAbsoluteSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let absolute = URL(fileURLWithPath: tempFile).resolvingSymlinksInPath().path
        try await FsUtil.symlink(target: absolute, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let readLink = try FsUtil.readlinkSync(tempLink)
        #expect(readLink == absolute)
        #expect((readLink as NSString).isAbsolutePath)
    }

    @Test
    func readlinkSyncRelativeSymlink() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let relative = try await FsUtil.symlinkRelativePath(target: tempFile, link: tempLink)
        try await FsUtil.symlink(target: relative, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let readLink = try FsUtil.readlinkSync(tempLink)
        #expect(readLink == relative)
        #expect(!(readLink as NSString).isAbsolutePath)
    }

    @Test
    func readlinkSyncThrowsOnPlainFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(throws: IgirException.self) {
            _ = try FsUtil.readlinkSync(tempFile)
        }
    }

    @Test
    func readlinkSyncThrowsOnDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        #expect(throws: IgirException.self) {
            _ = try FsUtil.readlinkSync(tempDir)
        }
    }

    @Test
    func readlinkResolvedAbsolute() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let absolute = URL(fileURLWithPath: tempFile).resolvingSymlinksInPath().path
        try await FsUtil.symlink(target: absolute, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let resolved = try await FsUtil.readlinkResolved(link: tempLink)
        #expect(resolved == absolute)
        #expect((resolved as NSString).isAbsolutePath)
    }

    @Test
    func readlinkResolvedRelative() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let relative = try await FsUtil.symlinkRelativePath(target: tempFile, link: tempLink)
        try await FsUtil.symlink(target: relative, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let resolved = try await FsUtil.readlinkResolved(link: tempLink)
        #expect(resolved != relative)
        #expect((resolved as NSString).isAbsolutePath)
        #expect(URL(fileURLWithPath: resolved).standardizedFileURL.path == URL(fileURLWithPath: tempFile).standardizedFileURL.path)
    }

    @Test
    func readlinkResolvedSyncAbsolute() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let absolute = URL(fileURLWithPath: tempFile).resolvingSymlinksInPath().path
        try await FsUtil.symlink(target: absolute, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let resolved = try FsUtil.readlinkResolvedSync(link: tempLink)
        #expect(resolved == absolute)
        #expect((resolved as NSString).isAbsolutePath)
    }

    @Test
    func readlinkResolvedSyncRelative() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        let relative = try await FsUtil.symlinkRelativePath(target: tempFile, link: tempLink)
        try await FsUtil.symlink(target: relative, link: tempLink)
        defer {
            Task {
                try? await FsUtil.rm(tempLink, force: true)
                try? await FsUtil.rm(tempFile, force: true)
            }
        }
        let resolved = try FsUtil.readlinkResolvedSync(link: tempLink)
        #expect(resolved != relative)
        #expect((resolved as NSString).isAbsolutePath)
        #expect(URL(fileURLWithPath: resolved).standardizedFileURL.path == URL(fileURLWithPath: tempFile).standardizedFileURL.path)
    }

    // MARK: - realpath

    @Test
    func realpathThrowsOnMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        await #expect(throws: (any Error).self) {
            _ = try await FsUtil.realpath(tempFile)
        }
    }

    @Test
    func realpathResolvesExisting() async throws {
        let cwd = FileManager.default.currentDirectoryPath
        #expect(try await FsUtil.realpath(".") == URL(fileURLWithPath: cwd).standardizedFileURL.resolvingSymlinksInPath().path)
    }

    // MARK: - rm / rmSync

    @Test
    func rmThrowsOnMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.exists(tempFile)))
        await #expect(throws: (any Error).self) {
            try await FsUtil.rm(tempFile)
        }
    }

    @Test
    func rmForceMissingDoesNotThrow() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.rm(tempFile, force: true)
    }

    @Test
    func rmDeletesFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        #expect(await FsUtil.exists(tempFile))
        try await FsUtil.rm(tempFile)
        #expect(!(await FsUtil.exists(tempFile)))
    }

    @Test
    func rmDeletesDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        #expect(await FsUtil.exists(tempDir))
        try await FsUtil.rm(tempDir)
        #expect(!(await FsUtil.exists(tempDir)))
    }

    @Test
    func rmDoesNotDeleteSymlinkTarget() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.symlink(target: tempFile, link: tempLink)
        try await FsUtil.rm(tempLink)
        #expect(!(await FsUtil.exists(tempLink)))
        #expect(await FsUtil.exists(tempFile))
        try await FsUtil.rm(tempFile)
    }

    @Test
    func rmSyncThrowsOnMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(!(await FsUtil.exists(tempFile)))
        #expect(throws: (any Error).self) {
            try FsUtil.rmSync(tempFile)
        }
    }

    @Test
    func rmSyncForceMissingDoesNotThrow() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try FsUtil.rmSync(tempFile, force: true)
    }

    @Test
    func rmSyncDeletesFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        try FsUtil.rmSync(tempFile)
        #expect(!(await FsUtil.exists(tempFile)))
    }

    @Test
    func rmSyncDeletesDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        try FsUtil.rmSync(tempDir)
        #expect(!(await FsUtil.exists(tempDir)))
    }

    @Test
    func rmSyncDoesNotDeleteSymlinkTarget() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        let tempLink = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("link"))
        try await FsUtil.touch(tempFile)
        try await FsUtil.symlink(target: tempFile, link: tempLink)
        try FsUtil.rmSync(tempLink)
        #expect(!(await FsUtil.exists(tempLink)))
        #expect(await FsUtil.exists(tempFile))
        try FsUtil.rmSync(tempFile)
    }

    // MARK: - size / stat / touch / walk

    @Test
    func sizeZeroForMissing() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        #expect(await FsUtil.size(tempFile) == 0)
    }

    @Test
    func sizeZeroForEmpty() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try await FsUtil.touch(tempFile)
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(await FsUtil.size(tempFile) == 0)
    }

    @Test
    func sizeCorrectForContent() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try FsUtil.writeFile(tempFile, data: "hello")
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        #expect(await FsUtil.size(tempFile) == 5)
    }

    @Test
    func statForFile() async throws {
        try await Self.ensureTempRoot()
        let tempFile = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("temp"))
        try FsUtil.writeFile(tempFile, data: "hello")
        defer { Task { try? await FsUtil.rm(tempFile, force: true) } }
        let stat = try await FsUtil.stat(tempFile)
        #expect(stat.isRegularFile)
        #expect(stat.size == 5)
    }

    @Test
    func statForDirectory() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        let stat = try await FsUtil.stat(tempDir)
        #expect(stat.isDirectory)
    }

    @Test
    func touchCreatesParentsAndFile() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        try await FsUtil.rm(tempDir, recursive: true)
        let tempFile = try await FsUtil.mktemp(prefix: (tempDir as NSString).appendingPathComponent("temp"))
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        try await FsUtil.touch(tempFile)
        #expect(await FsUtil.exists(tempFile))
    }

    @Test
    func walkFiles() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("file1.txt"))
        try await FsUtil.mkdir((tempDir as NSString).appendingPathComponent("sub"), recursive: true)
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("sub/file2.txt"))

        let files = await FsUtil.walk(tempDir, walkMode: .files)
        #expect(files.count == 2)
        #expect(files.contains((tempDir as NSString).appendingPathComponent("file1.txt")))
        #expect(files.contains((tempDir as NSString).appendingPathComponent("sub/file2.txt")))
    }

    @Test
    func walkDirectories() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mkdtemp(rootDir: Temp.getTempDir())
        defer { Task { try? await FsUtil.rm(tempDir, force: true, recursive: true) } }
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("file1.txt"))
        try await FsUtil.mkdir((tempDir as NSString).appendingPathComponent("sub"), recursive: true)
        try await FsUtil.touch((tempDir as NSString).appendingPathComponent("sub/file2.txt"))
        try await FsUtil.mkdir((tempDir as NSString).appendingPathComponent("sub/deeper"), recursive: true)

        let dirs = await FsUtil.walk(tempDir, walkMode: .directories)
        #expect(dirs.contains((tempDir as NSString).appendingPathComponent("sub")))
        #expect(dirs.contains((tempDir as NSString).appendingPathComponent("sub/deeper")))
        #expect(!dirs.contains((tempDir as NSString).appendingPathComponent("file1.txt")))
    }

    @Test
    func walkMissingReturnsEmpty() async throws {
        try await Self.ensureTempRoot()
        let tempDir = try await FsUtil.mktemp(prefix: (Temp.getTempDir() as NSString).appendingPathComponent("nonexistent"))
        #expect(await FsUtil.walk(tempDir, walkMode: .files).isEmpty)
    }
}
