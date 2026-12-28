import Foundation
import Observation
import SneckCore

/// Asks GitHub for the latest release, and only when told to.
@MainActor @Observable
final class UpdateChecker {
    enum State: Equatable { case idle, checking, upToDate, available(version: String, page: URL), failed }
    private(set) var state = State.idle

    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

    private struct Release: Decodable { let tag_name: String, html_url: URL }

    func check() async {
        guard state != .checking else { return }
        state = .checking
        do {
            var request = URLRequest(url: Links.latestRelease, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            // No release has been published yet.
            if status == 404 { return state = .upToDate }
            guard status == 200 else { return state = .failed }
            let release = try JSONDecoder().decode(Release.self, from: data)
            guard let latest = Version(release.tag_name), let current = Version(Self.version),
                  release.html_url.scheme == "https", release.html_url.host() == "github.com" else { return state = .failed }
            state = latest > current ? .available(version: release.tag_name, page: release.html_url) : .upToDate
        } catch {
            state = .failed
        }
    }
}
