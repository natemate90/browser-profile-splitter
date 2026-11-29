import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

final class StubServer: URLProtocol {
    private static let lock = NSLock()
    private static var requestedPaths: [String] = []

    static func wasAsked(for path: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return requestedPaths.contains(path)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let address = request.url else { return }
        StubServer.lock.lock()
        StubServer.requestedPaths.append(address.path)
        StubServer.lock.unlock()
        switch address.lastPathComponent {
        case "moved":
            redirect(from: address)
        case "missing":
            answer(address, status: 404, body: [Data("gone".utf8)])
        case "large":
            answer(address, status: 200, body: Array(repeating: Data(count: 1_000), count: 5))
        case "large-and-says-so":
            answer(address, status: 200, headers: ["Content-Length": "5000"], body: [])
        case "stalls":
            beginAnswer(address, status: 200, headers: [:], body: [Data("hel".utf8)])
        default:
            answer(address, status: 200, headers: ["Set-Cookie": "seen=yes"], body: [Data("hello".utf8), Data(" world".utf8)])
        }
    }

    private func redirect(from address: URL) {
        let target = address.deletingLastPathComponent().appendingPathComponent("elsewhere")
        guard let response = HTTPURLResponse(url: address, statusCode: 302, httpVersion: "HTTP/1.1",
                                             headerFields: ["Location": target.absoluteString]) else { return }
        client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
    }

    private func answer(_ address: URL, status: Int, headers: [String: String] = [:], body: [Data]) {
        beginAnswer(address, status: status, headers: headers, body: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func beginAnswer(_ address: URL, status: Int, headers: [String: String], body: [Data]) {
        guard let response = HTTPURLResponse(url: address, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        body.forEach { client?.urlProtocol(self, didLoad: $0) }
    }
}

@Suite struct HTTPSFetcherTests {
    let home: TestHome
    let stop = StopRequest()
    let fetcher: HTTPSFetcher
    let folder: String

    init() throws {
        home = try TestHome()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        fetcher = HTTPSFetcher(stop: stop, configuration: configuration)
        folder = "/" + UUID().uuidString
    }

    private func address(_ name: String, scheme: String = "https") throws -> URL {
        try #require(URL(string: "\(scheme)://updates.bravesoftware.com\(folder)/\(name)"))
    }

    private func failure(of work: () throws -> Void) -> FetchFailure? {
        do {
            try work()
            return nil
        } catch {
            return error as? FetchFailure
        }
    }

    @Test func returnsASmallAnswer() throws {
        defer { home.remove() }
        #expect(try fetcher.smallAnswer(from: address("feed"), atMost: 11) == Data("hello world".utf8))
    }

    @Test func refusesARedirectAndNeverAsksTheOtherAddress() throws {
        defer { home.remove() }
        let moved = try address("moved")
        #expect(failure { _ = try fetcher.smallAnswer(from: moved, atMost: 100) }
            == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(StubServer.wasAsked(for: "\(folder)/moved"))
        #expect(!StubServer.wasAsked(for: "\(folder)/elsewhere"))
    }

    @Test func refusesARedirectedDownloadAndWritesNothing() throws {
        defer { home.remove() }
        let moved = try address("moved")
        let file = home.root.appendingPathComponent("image.dmg")
        #expect(failure { try fetcher.download(moved, to: file, atMost: 100) { _ in } }
            == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(!StubServer.wasAsked(for: "\(folder)/elsewhere"))
        #expect(Files.size(of: file) == 0)
    }

    @Test func refusesAnAnswerWithAnErrorStatus() throws {
        defer { home.remove() }
        let missing = try address("missing")
        #expect(failure { _ = try fetcher.smallAnswer(from: missing, atMost: 100) }
            == .noAnswer(reason: "the server answered with an error"))
    }

    @Test func refusesAnAnswerLargerThanTheLimit() throws {
        defer { home.remove() }
        let large = try address("large")
        #expect(failure { _ = try fetcher.smallAnswer(from: large, atMost: 4_999) } == .largerThanAllowed)
        #expect(try fetcher.smallAnswer(from: large, atMost: 5_000).count == 5_000)
    }

    @Test func refusesAnAnswerThatSaysItIsLargerThanTheLimit() throws {
        defer { home.remove() }
        let large = try address("large-and-says-so")
        #expect(failure { _ = try fetcher.smallAnswer(from: large, atMost: 4_999) } == .largerThanAllowed)
    }

    @Test func refusesAnAddressThatIsNotHTTPS() throws {
        defer { home.remove() }
        let plain = try address("plain", scheme: "http")
        #expect(failure { _ = try fetcher.smallAnswer(from: plain, atMost: 100) }
            == .noAnswer(reason: "the address is not an HTTPS address"))
        #expect(!StubServer.wasAsked(for: "\(folder)/plain"))
    }

    @Test func downloadsToAFileAndReportsTheBytesSoFar() throws {
        defer { home.remove() }
        let file = home.root.appendingPathComponent("image.dmg")
        var reported: [Int] = []
        try fetcher.download(address("image"), to: file, atMost: 11) { reported.append($0) }
        #expect(try Data(contentsOf: file) == Data("hello world".utf8))
        #expect(reported.last == 11)
        #expect(reported == reported.sorted())
        let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o600)
    }

    @Test func stopsADownloadThatGrowsLargerThanAnnounced() throws {
        defer { home.remove() }
        let file = home.root.appendingPathComponent("image.dmg")
        let large = try address("large")
        #expect(failure { try fetcher.download(large, to: file, atMost: 2_500) { _ in } } == .largerThanAllowed)
        #expect((Files.size(of: file) ?? 0) <= 2_500)
    }

    @Test func neverWritesADownloadOverAFileOrThroughALink() throws {
        defer { home.remove() }
        let file = home.root.appendingPathComponent("image.dmg")
        let target = home.root.appendingPathComponent("target")
        let image = try address("image")
        try home.write("already here", to: file)
        #expect(failure { try fetcher.download(image, to: file, atMost: 11) { _ in } }
            == .noAnswer(reason: "the file could not be written"))
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        #expect(failure { try fetcher.download(image, to: file, atMost: 11) { _ in } }
            == .noAnswer(reason: "the file could not be written"))
        #expect(!home.exists(target))
    }

    @Test(arguments: [(HTTPSFetcher.TimeLimits.forSmallAnswers, 20.0, 60.0), (.forDownloads, 120.0, 3_600.0)])
    func everySessionItMakesKeepsNoCookiesNoCacheAndInsistsOnTLS12(
        _ limits: HTTPSFetcher.TimeLimits, _ secondsWithoutData: TimeInterval, _ secondsInTotal: TimeInterval) {
        defer { home.remove() }
        let session = fetcher.privateSession(within: limits, reportingTo: Transfer(limit: 1) { _ in })
        defer { session.invalidateAndCancel() }
        let inUse = session.configuration
        #expect(inUse.tlsMinimumSupportedProtocolVersion == .TLSv12)
        #expect(inUse.httpCookieStorage == nil)
        #expect(inUse.httpShouldSetCookies == false)
        #expect(inUse.urlCache == nil)
        #expect(inUse.urlCredentialStorage == nil)
        #expect(inUse.requestCachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(inUse.timeoutIntervalForRequest == secondsWithoutData)
        #expect(inUse.timeoutIntervalForResource == secondsInTotal)
    }

    @Test func aStopRequestEndsADownloadThatIsUnderWay() throws {
        defer { home.remove() }
        let stalls = try address("stalls")
        let file = home.root.appendingPathComponent("image.dmg")
        let started = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { [stop] in stop.request(bySignal: SIGTERM) }
        #expect(throws: StopRequested(signal: SIGTERM)) {
            try fetcher.download(stalls, to: file, atMost: 100) { _ in }
        }
        #expect(Date().timeIntervalSince(started) < 10)
        #expect(StubServer.wasAsked(for: "\(folder)/stalls"))
    }

    @Test func asksNothingOnceAStopWasRequested() throws {
        defer { home.remove() }
        stop.request(bySignal: SIGINT)
        let feed = try address("never-asked")
        #expect(throws: StopRequested(signal: SIGINT)) { _ = try fetcher.smallAnswer(from: feed, atMost: 100) }
        #expect(!StubServer.wasAsked(for: "\(folder)/never-asked"))
    }
}

@Suite struct FetchReasonTests {
    @Test(arguments: [
        (URLError.Code.cannotFindHost, "the host name could not be found"),
        (.dnsLookupFailed, "the host name could not be found"),
        (.cannotConnectToHost, "no connection could be made"),
        (.notConnectedToInternet, "no connection could be made"),
        (.networkConnectionLost, "no connection could be made"),
        (.timedOut, "it took too long"),
        (.secureConnectionFailed, "the secure connection could not be trusted"),
        (.serverCertificateUntrusted, "the secure connection could not be trusted"),
        (.serverCertificateHasBadDate, "the secure connection could not be trusted"),
        (.badServerResponse, "network error -1011"),
    ])
    func saysInPlainWordsWhyThereWasNoAnswer(_ code: URLError.Code, _ reason: String) {
        #expect(FetchReason.of(URLError(code)) == reason)
    }
}

@Suite struct RetriesTests {
    final class Count {
        var asked = 0
        var pauses: [Int] = []
        var announced: [Int] = []
    }

    private func attempt(failing failures: Int, with failure: FetchFailure, _ count: Count) throws -> String {
        try Retries(pause: { count.pauses.append($0) }).attempt(sayingBeforeEachWait: { count.announced.append($0) }) {
            count.asked += 1
            if count.asked <= failures { throw failure }
            return "answer"
        }
    }

    @Test func asksFourTimesAndWaits5Then15Then45Seconds() {
        let count = Count()
        #expect(throws: FetchFailure.noAnswer(reason: "down")) {
            try attempt(failing: 99, with: .noAnswer(reason: "down"), count)
        }
        #expect(count.asked == 4)
        #expect(count.pauses == [5, 15, 45])
        #expect(count.announced == [5, 15, 45])
    }

    @Test func stopsWaitingOnceThereIsAnAnswer() throws {
        let count = Count()
        #expect(try attempt(failing: 2, with: .noAnswer(reason: "down"), count) == "answer")
        #expect(count.asked == 3)
        #expect(count.pauses == [5, 15])
    }

    @Test func doesNotAskAgainWhenAStopIsRequestedDuringAWait() {
        let count = Count()
        let retries = Retries(pause: { _ in throw StopRequested(signal: SIGTERM) })
        #expect(throws: StopRequested(signal: SIGTERM)) {
            try retries.attempt(sayingBeforeEachWait: { _ in }) {
                count.asked += 1
                throw FetchFailure.noAnswer(reason: "down")
            }
        }
        #expect(count.asked == 1)
    }

    @Test func doesNotAskAgainAfterAnAnswerThatIsTooLarge() {
        let count = Count()
        #expect(throws: FetchFailure.largerThanAllowed) { try attempt(failing: 99, with: .largerThanAllowed, count) }
        #expect(count.asked == 1)
        #expect(count.pauses.isEmpty)
    }
}

@Suite struct DownloadPaceTests {
    let start = Date(timeIntervalSince1970: 1_000_000)

    private func verdicts(_ arrivals: [(bytes: Int, second: TimeInterval)]) -> [Bool] {
        var pace = DownloadPace(startingAt: start)
        return arrivals.map { pace.isTooSlow(after: $0.bytes, at: start.addingTimeInterval($0.second)) }
    }

    @Test func acceptsASlowStartWithinTwoMinutes() {
        #expect(verdicts([(1, 119)]) == [false])
    }

    @Test func stopsADownloadUnder20KilobytesPerSecondOverTwoMinutes() {
        #expect(verdicts([(20_479 * 120, 120)]) == [true])
    }

    @Test func acceptsADownloadAtTheSlowestAllowedSpeedAndStartsANewPeriod() {
        #expect(verdicts([(20_480 * 120, 120), (1, 239), (1, 240)]) == [false, false, true])
    }
}

@Suite struct AppcastTests {
    private func downloads(_ items: String) -> [AppcastDownload] {
        Appcast.downloads(in: Data("<rss xmlns:sparkle=\"x\"><channel>\(items)</channel></rss>".utf8))
    }

    @Test func readsTheAttributesOfEachDownload() {
        let found = downloads("<item><enclosure url=\"https://a\" sparkle:version=\"201.5\" "
            + "sparkle:shortVersionString=\"1.101.5.0\" length=\"7\"/></item><item><enclosure url=\"https://b\"/></item>")
        #expect(found.count == 2)
        #expect(found.first?.address == "https://a")
        #expect(found.first?.build == "201.5")
        #expect(found.first?.shortVersion == "1.101.5.0")
        #expect(found.first?.size == "7")
        #expect(found.last?.build == nil)
    }

    @Test func ignoresDownloadsThatAreNotDirectlyInAnItem() {
        #expect(downloads("<enclosure url=\"https://a\"/><item><deltas><enclosure url=\"https://b\"/></deltas></item>").isEmpty)
        #expect(Appcast.downloads(in: Data("<feed><channel><item><enclosure url=\"https://a\"/></item></channel></feed>".utf8)).isEmpty)
    }

    @Test func readsNoValueThatIsGivenTwiceUnderTwoPrefixes() {
        let found = downloads("<item><enclosure version=\"1.1\" sparkle:version=\"201.5\"/></item>")
        #expect(found.first?.build == nil)
    }

    @Test func findsNothingInAFeedThatIsCutOff() {
        #expect(Appcast.downloads(in: Data("<rss><channel><item><enclosure url=\"https://a\"/></item>".utf8)).isEmpty)
    }

    @Test func findsNothingInAFeedThatDeclaresEntities() {
        let feed = "<!DOCTYPE rss [<!ENTITY a \"https://a\">]><rss><channel><item><enclosure url=\"&a;\"/></item></channel></rss>"
        #expect(Appcast.downloads(in: Data(feed.utf8)).isEmpty)
    }
}
