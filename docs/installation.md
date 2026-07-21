# Installation

Igir is a Swift package targeting **macOS 13+**. Packaging for other platforms is not decided yet.

## From source (Swift Package Manager)

Requires [Swift 5.9+](https://www.swift.org/install/). Compression backends (`zlib`, `zstd`) are pulled in as SPM packages—no Homebrew libs needed for the default build.

Clone the repository, then:

```shell
swift run igir [commands..] [options]
```

for example:

```shell
swift run igir copy extract --dat "*.dat" --input ROMs --output ROMs-Sorted --dir-dat-name
```

Build a release binary:

```shell
swift build -c release
.build/release/igir --help
```

## Optional native backends

CHD (MAME chdman) and Dolphin archive backends are gated in `Package.swift` (`hasMameChdman`, `hasDolphinTool`). Enable them only after initializing the git submodules under `packages/chdman/deps/mame` and `packages/dolphin-tool/deps/dolphin`.

## Help

```shell
swift run igir --help
```
