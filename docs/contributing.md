# Contribution Guidelines

Welcome! If you're viewing this, it means that you're likely interested in contributing to the project. That's fantastic!

The following is a set of guidelines for contributing to Igir. These guidelines are published to clarify expectations and reduce potential conflict of opinions.

## Feature requests & bug reports

Feedback is a gift! Your feature requests and bug reports help improve the project for everyone.

If you have an idea for a new feature, please [search for if an active issue already exists](https://github.com/emmercm/igir/issues). If an existing issue doesn't already exist, please submit a detailed [feature request](https://github.com/emmercm/igir/issues/new/choose) in GitHub. If you're not sure if your idea is ready for a full request, feel free to start a [discussion](https://github.com/emmercm/igir/discussions) in GitHub for feedback instead - it can always be turned into a feature request later!

If you are experiencing an issues, please submit a detailed [bug report](https://github.com/emmercm/igir/issues/new/choose) in GitHub.

## Discussions

[GitHub discussions](https://github.com/emmercm/igir/discussions) are a great tool for a number of topics:

- Getting help with Igir CLI syntax or usage
- Clarifying support for specific features or scenarios
- Brainstorming new feature requests
- ...and more!

Discussions are intended to be low-pressure spaces for questions and collaboration, please feel free to use them openly!

## Coding standards

Igir is written in **Swift** as a Swift Package (`Package.swift`). Prefer:

- async/await and actors for concurrency
- Codable / typed models over dictionary trees
- Foundation and well-maintained SPM packages over bespoke wrappers
- Idiomatic Swift APIs (properties over `getFoo()`/`setFoo()` when touching new code)

## Getting started

1. Install Swift 5.9+ and Homebrew `zstd` (for the zstd C wrapper). zlib is provided by the SPM `zlib` package.
2. Clone the repo and open it in Xcode or use the CLI:

```shell
swift build
swift test
swift run igir --help
```

For tests that should treat the process as a test runner (null terminal, unique temp dirs, no file cache persistence), set:

```shell
export IGIR_TEST=1
```

## Pull requests

When submitting a PR:

- [ ] `swift build` succeeds locally (or document native dependency gaps such as missing `zstd.h`)
- [ ] `swift test` has been run for the areas you touched
- [ ] Behavior changes are called out in the PR description
