import Foundation
import Version

/// Check for a newer version and log if one is found.
public final class UpdateChecker {
    public init() {}

    public func check() async {
        guard let latest = try? await Self.getVersion(packageName: PackageInfo.name) else { return }
        guard let current = Version(PackageInfo.version), latest > current else { return }

        var message = "An update is available, get v\(latest)"
        if await Self.isHomebrew() {
            message += " via Homebrew: brew upgrade \(PackageInfo.name)"
        } else {
            let gitHubUrl = "https://github.com/emmercm/\(PackageInfo.name)/releases/latest"
            message += " on GitHub: \(gitHubUrl)"
        }
        Logger.shared.notice(message)
    }

    private static func getVersion(packageName: String) async throws -> Version {
        guard let url = URL(string: "https://registry.npmjs.org/\(packageName)/latest") else {
            throw IgirException("invalid npm URL")
        }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.httpMethod = "GET"
        let (data, _) = try await URLSession.shared.data(for: request)
        struct NPMResponse: Decodable { let version: String }
        let response = try JSONDecoder().decode(NPMResponse.self, from: data)
        guard let version = Version(response.version) else {
            throw IgirException("failed to get latest version from npmjs.org")
        }
        return version
    }

    private static func isHomebrew() async -> Bool {
        guard let brew = try? await ProcessRunner.which("brew") else { return false }
        do {
            let prefix = try await ProcessRunner.runCapture(brew, arguments: ["--prefix"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let execPath = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().path
            return execPath.hasPrefix((prefix as NSString).appendingPathComponent("bin"))
        } catch {
            return false
        }
    }
}
