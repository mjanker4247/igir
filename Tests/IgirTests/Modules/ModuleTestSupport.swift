import Foundation
import Testing

@testable import IgirCore

/// Shared helpers for Modules tests (progress bars, fixtures, options).
enum ModuleTestSupport {
    static let multiBar = MultiBar.create()

    static func progressBar() -> ProgressBar {
        multiBar.addSingleBar()
    }

    static func fixturePath(_ components: String...) -> String {
        fixturePath(Array(components))
    }

    static func fixturePath(_ components: [String]) -> String {
        var url = Bundle.module.resourceURL!.appendingPathComponent("Fixtures")
        for component in components {
            url = url.appendingPathComponent(component)
        }
        return url.path
    }

    static func options(_ mutate: (inout OptionsProps) -> Void = { _ in }) -> Options {
        var props = OptionsProps()
        mutate(&props)
        return Options(props)
    }

    static func mappableSemaphore() -> MappableSemaphore {
        MappableSemaphore(threads: max(1, ProcessInfo.processInfo.activeProcessorCount))
    }

    static func fileFactory() -> FileFactory {
        FileFactory(fileCache: FileCache())
    }
}
