import Foundation

public struct AppRelease {
    public static let checkAddress =
        "https://api.github.com/repos/natemate90/browser-profile-splitter/releases/latest"
    public static let downloadPage = "https://github.com/natemate90/browser-profile-splitter/releases/latest"
    static let largestAnswer = 1_048_576

    private struct Answer: Decodable {
        let tag_name: String
    }

    private let fetcher: Fetcher

    public init() {
        self.init(fetcher: HTTPSFetcher(stop: StopRequest()))
    }

    init(fetcher: Fetcher) {
        self.fetcher = fetcher
    }

    public func newerVersion(than current: String = ProductVersion.text) throws -> String? {
        let latest = try latestVersion()
        return Version.isNewer(latest, than: Version(current)) ? latest.description : nil
    }

    private func latestVersion() throws -> Version {
        let bytes = try answer()
        guard let tag = try? JSONDecoder().decode(Answer.self, from: bytes).tag_name,
              tag.wholeMatch(of: #/v[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}/#) != nil,
              let version = Version(String(tag.dropFirst())) else {
            throw Problem("GitHub's answer about the newest version of this app could not be read.")
        }
        return version
    }

    private func answer() throws -> Data {
        guard let address = URL(string: AppRelease.checkAddress) else {
            throw Problem("the address of the check for a new version is not valid.")
        }
        do {
            return try fetcher.smallAnswer(from: address, atMost: AppRelease.largestAnswer)
        } catch FetchFailure.noAnswer(let reason) {
            throw Problem("the check for a new version of this app failed: \(reason).")
        } catch FetchFailure.largerThanAllowed {
            throw Problem("the check for a new version of this app failed: the answer was too large.")
        }
    }
}
