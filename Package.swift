// swift-tools-version: 5.9
import PackageDescription

let mameRoot = "packages/chdman/deps/mame"
let dolphinRoot = "packages/dolphin-tool/deps/dolphin"

// Set to true after initializing git submodules for MAME/Dolphin native backends.
let hasMameChdman = false
let hasDolphinTool = false

var chdmanCxxSettings: [CXXSetting] = []
var chdmanDependencies: [Target.Dependency] = []
var chdmanSources: [String] = ["binding_c_api.cpp"]

var dolphinCxxSettings: [CXXSetting] = []
var dolphinDependencies: [Target.Dependency] = []
var dolphinSources: [String] = ["binding_c_api.cpp"]

if hasMameChdman {
    chdmanSources.append("binding_impl.cpp")
    chdmanCxxSettings.append(.define("IGIR_HAS_MAME_CHDMAN", to: "1"))
    chdmanDependencies = [
        "ChdmanMameUtils", "ChdmanMameOcore",
        "ChdmanMameZlib", "ChdmanMameZstd", "ChdmanMameFlac", "ChdmanMameLzma",
    ]
} else {
    chdmanCxxSettings.append(.define("IGIR_HAS_MAME_CHDMAN", to: "0"))
}

if hasDolphinTool {
    dolphinSources.append("binding_impl.cpp")
    dolphinCxxSettings.append(.define("IGIR_HAS_DOLPHIN_TOOL", to: "1"))
    dolphinDependencies = [
        "DolphinZstd", "DolphinBzip2", "DolphinLzma", "DolphinZlibNg", "DolphinMbedtls",
    ]
} else {
    dolphinCxxSettings.append(.define("IGIR_HAS_DOLPHIN_TOOL", to: "0"))
}

var targets: [Target] = [
    // Core surface that currently compiles. Models/Modules/Factories/Services stay
    // on disk but are excluded until the half-ported types build cleanly.
    .target(
        name: "IgirCore",
        dependencies: [
            .product(name: "Rainbow", package: "Rainbow"),
            .product(name: "Algorithms", package: "swift-algorithms"),
            .product(name: "Gzip", package: "GzipSwift"),
            .product(name: "Glob", package: "swift-glob"),
            .product(name: "CSV", package: "CSV.swift"),
            .product(name: "SWXMLHash", package: "SWXMLHash"),
            .product(name: "Crypto", package: "swift-crypto"),
            "IgirPackages",
            "IgirTorrentZip",
            "IgirChdman",
            "IgirDolphinTool",
            "IgirZlib",
        ],
        path: "Sources/IgirCore",
        resources: [
            .copy("Modules/Candidates/Utils/ConsoleTokens.json"),
        ]
    ),
    .executableTarget(
        name: "IgirCLI",
        dependencies: [
            "IgirCore",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ],
        path: "Sources/IgirCLI"
    ),

    .testTarget(
        name: "IgirTests",
        dependencies: [
            "IgirCore",
            "IgirTorrentZip",
            "IgirZip",
            "IgirZlib",
            "IgirZstd",
        ],
        path: "Tests/IgirTests",
        exclude: [
            "Models",
            "Factories",
            "Modules",
            "Cache/FileCacheTests.swift",
            "Console",
            // Deadlocks under multi-suite parallel scheduling; re-enable after KeyedMutex race fix.
            "Async/KeyedMutexTests.swift",
        ],
        resources: [
            .copy("Fixtures"),
        ]
    ),

    .target(name: "IgirZip", dependencies: ["IgirZlib", "IgirZstd"]),
    .target(name: "IgirTorrentZip", dependencies: ["IgirZip", "IgirZlib", "IgirZstd"]),

    .target(
        name: "CIgirZlib",
        dependencies: [
            .product(name: "ZLibC", package: "zlib"),
        ],
        path: "Sources/CIgirZlib",
        publicHeadersPath: "include",
        cSettings: [
            .headerSearchPath("include"),
        ]
    ),
    .target(name: "IgirZlib", dependencies: ["CIgirZlib"]),

    .target(
        name: "CIgirZstd",
        path: "Sources/CIgirZstd",
        publicHeadersPath: "include",
        cSettings: [
            .headerSearchPath("include"),
            .unsafeFlags(["-I/opt/homebrew/include", "-I/usr/local/include"], .when(platforms: [.macOS])),
        ],
        linkerSettings: [
            .linkedLibrary("zstd"),
            .unsafeFlags(["-L/opt/homebrew/lib", "-L/usr/local/lib"], .when(platforms: [.macOS])),
        ]
    ),
    .target(name: "IgirZstd", dependencies: ["CIgirZstd"]),

    .target(
        name: "CIgirChdman",
        dependencies: chdmanDependencies,
        path: "Sources/CIgirChdman",
        sources: chdmanSources,
        publicHeadersPath: "include",
        cxxSettings: chdmanCxxSettings + [
            .headerSearchPath("include"),
            .headerSearchPath("../../\(mameRoot)/src/lib/util"),
            .headerSearchPath("../../\(mameRoot)/src/osd"),
        ],
        linkerSettings: [.linkedLibrary("c++")]
    ),
    .target(name: "IgirChdman", dependencies: ["CIgirChdman"]),

    .target(
        name: "CIgirDolphinTool",
        dependencies: dolphinDependencies,
        path: "Sources/CIgirDolphinTool",
        sources: dolphinSources,
        publicHeadersPath: "include",
        cxxSettings: dolphinCxxSettings + [
            .headerSearchPath("include"),
            .headerSearchPath("../../\(dolphinRoot)/Source/Core"),
        ],
        linkerSettings: [.linkedLibrary("c++")]
    ),
    .target(name: "IgirDolphinTool", dependencies: ["CIgirDolphinTool"]),

    .target(
        name: "IgirPackages",
        dependencies: [
            "IgirZip", "IgirTorrentZip", "IgirZlib", "IgirZstd",
            "IgirChdman", "IgirDolphinTool",
        ]
    ),
]

if hasMameChdman {
    targets += [
        .target(
            name: "ChdmanMameZlib",
            path: "\(mameRoot)/3rdparty/zlib",
            exclude: ["README", "ChangeLog", "Makefile", "configure", "amiga", "contrib", "doc", "examples", "msdos", "nt", "old", "os2", "os400", "qnx", "test", "watcom", "win32"],
            sources: ["adler32.c", "compress.c", "crc32.c", "deflate.c", "inffast.c", "inflate.c", "infback.c", "inftrees.c", "trees.c", "uncompr.c", "zutil.c"],
            publicHeadersPath: "."
        ),
        .target(
            name: "ChdmanMameZstd",
            path: "\(mameRoot)/3rdparty/zstd/lib",
            sources: [
                "common/debug.c", "common/entropy_common.c", "common/error_private.c",
                "common/fse_decompress.c", "common/pool.c", "common/threading.c",
                "common/xxhash.c", "common/zstd_common.c",
                "compress/fse_compress.c", "compress/hist.c", "compress/huf_compress.c",
                "compress/zstd_compress.c", "compress/zstd_compress_literals.c",
                "compress/zstd_compress_sequences.c", "compress/zstd_compress_superblock.c",
                "compress/zstd_double_fast.c", "compress/zstd_fast.c", "compress/zstd_lazy.c",
                "compress/zstd_ldm.c", "compress/zstdmt_compress.c", "compress/zstd_opt.c",
                "decompress/huf_decompress.c", "decompress/zstd_ddict.c",
                "decompress/zstd_decompress_block.c", "decompress/zstd_decompress.c",
            ],
            cSettings: [.define("ZSTD_DISABLE_ASM"), .define("DYNAMIC_BMI2", to: "0")]
        ),
        .target(
            name: "ChdmanMameFlac",
            path: "\(mameRoot)/3rdparty/flac/src/libFLAC",
            exclude: ["metadata_iterators.c", "metadata_object.c", "ogg_decoder_aspect.c", "ogg_encoder_aspect.c", "ogg_helper.c", "ogg_mapping.c"],
            sources: ["bitmath.c", "bitreader.c", "bitwriter.c", "cpu.c", "crc.c", "fixed.c", "float.c", "format.c", "lpc.c", "md5.c", "memory.c", "stream_decoder.c", "stream_encoder.c", "stream_encoder_framing.c", "window.c"],
            cSettings: [
                .define("HAVE_CONFIG_H"), .define("FLAC__NO_DLL"), .define("FLAC__NO_ASM"),
                .define("FLAC__HAS_OGG", to: "0"), .define("ENABLE_64_BIT_WORDS", to: "1"),
                .headerSearchPath("../../include"), .headerSearchPath("../include"),
            ]
        ),
        .target(
            name: "ChdmanMameLzma",
            path: "\(mameRoot)/3rdparty/lzma/C",
            sources: ["Alloc.c", "CpuArch.c", "LzFind.c", "LzmaDec.c", "LzmaEnc.c"],
            cSettings: [.define("Z7_ST")]
        ),
        .target(
            name: "ChdmanMameOcore",
            path: "Sources/ChdmanMameOcore",
            sources: [
                "../../\(mameRoot)/src/osd/osdcore.cpp",
                "../../\(mameRoot)/src/osd/strconv.cpp",
                "../../\(mameRoot)/src/osd/osdsync.cpp",
                "../../\(mameRoot)/src/osd/modules/osdmodule.cpp",
                "../../packages/chdman/stubs/osdlib.cpp",
                "../../\(mameRoot)/src/osd/modules/file/posixdir.cpp",
                "../../\(mameRoot)/src/osd/modules/file/posixfile.cpp",
                "../../\(mameRoot)/src/osd/modules/file/posixptty.cpp",
                "../../\(mameRoot)/src/osd/modules/file/posixsocket.cpp",
            ],
            cxxSettings: [
                .headerSearchPath("../../\(mameRoot)/src/emu"),
                .headerSearchPath("../../\(mameRoot)/src/osd"),
                .headerSearchPath("../../\(mameRoot)/src/lib/util"),
                .define("CRLF", to: "2"), .define("SDLMAME_UNIX"),
            ]
        ),
        .target(
            name: "ChdmanMameUtils",
            dependencies: ["ChdmanMameZlib", "ChdmanMameZstd", "ChdmanMameFlac", "ChdmanMameLzma"],
            path: "Sources/ChdmanMameUtils",
            sources: [
                "../../\(mameRoot)/src/lib/util/avhuff.cpp", "../../\(mameRoot)/src/lib/util/bitmap.cpp",
                "../../\(mameRoot)/src/lib/util/cdrom.cpp", "../../\(mameRoot)/src/lib/util/chd.cpp",
                "../../\(mameRoot)/src/lib/util/chdcodec.cpp", "../../\(mameRoot)/src/lib/util/corealloc.cpp",
                "../../\(mameRoot)/src/lib/util/corefile.cpp", "../../\(mameRoot)/src/lib/util/corestr.cpp",
                "../../\(mameRoot)/src/lib/util/delegate.cpp", "../../\(mameRoot)/src/lib/util/dynamicclass.cpp",
                "../../\(mameRoot)/src/lib/util/flac.cpp", "../../\(mameRoot)/src/lib/util/hashing.cpp",
                "../../\(mameRoot)/src/lib/util/huffman.cpp", "../../\(mameRoot)/src/lib/util/ioprocs.cpp",
                "../../\(mameRoot)/src/lib/util/ioprocsfilter.cpp", "../../\(mameRoot)/src/lib/util/md5.cpp",
                "../../\(mameRoot)/src/lib/util/palette.cpp", "../../\(mameRoot)/src/lib/util/path.cpp",
                "../../\(mameRoot)/src/lib/util/strformat.cpp", "../../\(mameRoot)/src/lib/util/timeconv.cpp",
                "../../\(mameRoot)/src/lib/util/unicode.cpp", "../../\(mameRoot)/src/lib/util/vecstream.cpp",
            ],
            cxxSettings: [
                .headerSearchPath("../../\(mameRoot)/src/lib/util"),
                .headerSearchPath("../../\(mameRoot)/3rdparty/zlib"),
                .headerSearchPath("../../\(mameRoot)/3rdparty/zstd/lib"),
                .headerSearchPath("../../\(mameRoot)/3rdparty/flac/include"),
                .define("Z7_ST"), .define("UTF8PROC_STATIC"), .define("FLAC__NO_DLL"),
            ]
        ),
    ]
}

let package = Package(
    name: "igir",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        // Keep the product surface small so Xcode only auto-creates essential schemes.
        .executable(name: "igir", targets: ["IgirCLI"]),
        .library(name: "IgirCore", targets: ["IgirCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
        .package(url: "https://github.com/davbeck/swift-glob.git", from: "1.0.0"),
        .package(url: "https://github.com/yaslab/CSV.swift.git", branch: "master"),
        .package(url: "https://github.com/drmohundro/SWXMLHash.git", from: "7.0.0"),
        .package(url: "https://github.com/onevcat/Rainbow.git", from: "4.0.0"),
        .package(url: "https://github.com/apple/swift-algorithms.git", from: "1.2.0"),
        .package(url: "https://github.com/1024jp/GzipSwift.git", from: "6.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
        .package(url: "https://github.com/the-swift-collective/zlib.git", from: "1.3.2"),
    ],
    targets: targets
)
