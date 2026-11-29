import Foundation

struct Announcement: Equatable {
    let version: String
    let build: String
    let address: URL
    let size: Int

    var megabytes: Int { (size + 524_288) / 1_048_576 }
}

struct BraveServers {
    static let largestVersionAnswer = 64
    static let largestFeed = 1_048_576
    static let largestImage = 1_073_741_824

    let fetcher: Fetcher
    let retries: Retries
    let messages: UpdaterMessages

    func latestVersion() throws -> String {
        let notAVersion = UpdateStop.failed("versions.brave.com did not answer with a version number.")
        let answer = try ask(Brave.versionAddress, atMost: BraveServers.largestVersionAnswer, orWhenLarger: notAVersion)
        guard var version = String(data: answer, encoding: .utf8) else { throw notAVersion }
        while version.last == "\n" { version.removeLast() }
        guard Brave.isAnnouncedVersion(version) else { throw notAVersion }
        return version
    }

    func announcement(of version: String) throws -> Announcement {
        let feed = try ask(Brave.feedAddress, atMost: BraveServers.largestFeed,
                           orWhenLarger: .failed("Brave's update feed is larger than allowed."))
        let download = try onlyDownload(of: version, in: feed)
        let build = try validBuild(of: download, for: version)
        return Announcement(version: version, build: build, address: try expectedAddress(of: download, build: build),
                            size: try validSize(of: download))
    }

    func download(_ announcement: Announcement, to file: URL, progress: @escaping (Int) -> Void) throws {
        do {
            try retries.attempt(sayingBeforeEachWait: sayDownloadStopped) {
                try? FileManager.default.removeItem(at: file)
                try fetcher.download(announcement.address, to: file, atMost: announcement.size, progress: progress)
            }
        } catch FetchFailure.noAnswer(let reason) {
            throw UpdateStop.network("the download from \(Brave.downloadHost) failed after several tries, \(reason).")
        } catch FetchFailure.largerThanAllowed {
            throw UpdateStop.failed("check failed: download size (got more than \(announcement.size) bytes, "
                + "Brave announced \(announcement.size)).")
        }
    }

    private func ask(_ address: String, atMost limit: Int, orWhenLarger tooLarge: UpdateStop) throws -> Data {
        guard let place = URL(string: address), let host = place.host else {
            throw UpdateStop.failed("the address \(address) is not valid.")
        }
        do {
            return try retries.attempt(sayingBeforeEachWait: sayNoAnswerYet) {
                try fetcher.smallAnswer(from: place, atMost: limit)
            }
        } catch FetchFailure.noAnswer(let reason) {
            throw UpdateStop.network("\(host) gave no answer after several tries, \(reason).")
        } catch FetchFailure.largerThanAllowed {
            throw tooLarge
        }
    }

    private func sayNoAnswerYet(waiting seconds: Int) {
        messages.output.warning("No answer from Brave. Trying again in \(seconds) seconds.")
    }

    private func sayDownloadStopped(waiting seconds: Int) {
        messages.say("The download stopped. Trying again in \(seconds) seconds.")
    }

    private func onlyDownload(of version: String, in feed: Data) throws -> AppcastDownload {
        let matching = Appcast.downloads(in: feed).filter { [version, version + ".0"].contains($0.shortVersion) }
        guard matching.count == 1, let download = matching.first else {
            throw UpdateStop.failed("Brave's update feed does not list version \(version) exactly once, "
                + "so there is no download address.")
        }
        return download
    }

    private func validBuild(of download: AppcastDownload, for version: String) throws -> String {
        guard let build = download.build, Brave.isBuildNumber(build) else {
            throw UpdateStop.failed("Brave's update feed gives no valid build number for version \(version).")
        }
        return build
    }

    private func expectedAddress(of download: AppcastDownload, build: String) throws -> URL {
        let expected = Brave.downloadAddress(ofBuild: build)
        guard download.address == expected, let address = URL(string: expected) else {
            throw UpdateStop.failed("the download address in Brave's update feed is not the expected address "
                + "on \(Brave.downloadHost).")
        }
        return address
    }

    private func validSize(of download: AppcastDownload) throws -> Int {
        guard let text = download.size, text.wholeMatch(of: #/[1-9][0-9]{0,11}/#) != nil,
              let size = Int(text), size <= BraveServers.largestImage else {
            throw UpdateStop.failed("Brave's update feed gives no valid size for the disk image, or it is over the limit.")
        }
        return size
    }
}
