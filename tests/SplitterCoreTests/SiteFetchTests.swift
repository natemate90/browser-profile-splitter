import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct RedirectPolicyTests {
    private func response(_ status: Int) throws -> HTTPURLResponse {
        let address = try #require(URL(string: "https://example.com/a"))
        return try #require(HTTPURLResponse(url: address, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [:]))
    }

    @Test func theDefaultOfTheFetcherRefusesEveryRedirect() throws {
        let target = try #require(URL(string: "https://example.com/b"))
        #expect(!RedirectPolicy.refuseAll.allows(try response(302), to: target, afterFollowing: 0))
    }

    @Test func followsOnlyAsOftenAsAllowedAndOnlyToAllowedAddresses() throws {
        let inside = try #require(URL(string: "https://example.com/b"))
        let outside = try #require(URL(string: "https://other.example/b"))
        let policy = RedirectPolicy.follow(atMost: 3) { $0.host == "example.com" }
        #expect(policy.allows(try response(302), to: inside, afterFollowing: 0))
        #expect(policy.allows(try response(302), to: inside, afterFollowing: 2))
        #expect(!policy.allows(try response(302), to: inside, afterFollowing: 3))
        #expect(!policy.allows(try response(302), to: outside, afterFollowing: 0))
        #expect(!policy.allows(try response(302), to: nil, afterFollowing: 0))
    }

    @Test(arguments: [(301, true), (302, true), (303, true), (307, true), (308, true), (300, false), (304, false),
                      (305, false), (200, false)])
    func followsOnlyTheFiveStatusesThatMoveAnAnswer(_ status: Int, _ isFollowed: Bool) throws {
        let target = try #require(URL(string: "https://example.com/b"))
        let policy = RedirectPolicy.follow(atMost: 3) { _ in true }
        #expect(policy.allows(try response(status), to: target, afterFollowing: 0) == isFollowed)
    }
}

@Suite struct HTTPSSiteFetcherTests {
    let stub = StubbedSite()
    let site: Site

    init() throws {
        let home = try #require(SiteAddress(stub.home + "/"))
        site = try #require(Site(startingAt: home))
    }

    private func answer(from text: String, atMost limit: Int = 1_000) throws -> SiteAnswer {
        try stub.fetcher.answer(from: try #require(SiteAddress(text)), atMost: limit, stayingIn: site)
    }

    private func failure(from text: String, atMost limit: Int = 1_000) -> FetchFailure? {
        do {
            _ = try answer(from: text, atMost: limit)
            return nil
        } catch {
            return error as? FetchFailure
        }
    }

    private func serveChain(of redirects: Int) {
        for step in 0..<redirects {
            stub.serve("\(stub.home)/step\(step)", .moved(to: "\(stub.home)/step\(step + 1)"))
        }
        stub.serve("\(stub.home)/step\(redirects)", .page("the end"))
    }

    @Test func returnsTheAnswerAndTheAddressItCameFrom() throws {
        stub.serve(stub.home + "/page", .page("hello"))
        let answer = try answer(from: stub.home + "/page")
        #expect(answer.bytes == Data("hello".utf8))
        #expect(answer.address.text == stub.home + "/page")
    }

    @Test func followsARedirectInsideTheSiteAndSaysWhereTheAnswerCameFrom() throws {
        stub.serve(stub.home + "/", .moved(to: stub.withWWW + "/start/"))
        stub.serve(stub.withWWW + "/start/", .page("hello"))
        let answer = try answer(from: stub.home + "/")
        #expect(answer.bytes == Data("hello".utf8))
        #expect(answer.address.text == stub.withWWW + "/start/")
        #expect(stub.asked == [stub.home + "/", stub.withWWW + "/start/"])
    }

    @Test(arguments: [301, 302, 303, 307, 308])
    func followsEachOfTheFiveStatusesThatMoveAnAnswer(_ status: Int) throws {
        stub.serve(stub.home + "/old", .moved(to: stub.home + "/new", status: status))
        stub.serve(stub.home + "/new", .page("hello"))
        #expect(try answer(from: stub.home + "/old").address.text == stub.home + "/new")
    }

    @Test func refusesARedirectToAnotherSiteAndNeverAsksIt() throws {
        stub.serve(stub.home + "/", .moved(to: stub.otherSite + "/landing"))
        stub.serve(stub.otherSite + "/landing", .page("hello"))
        #expect(failure(from: stub.home + "/") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked == [stub.home + "/"])
    }

    @Test func refusesARedirectToASiteThatOnlyStartsWithTheSameName() throws {
        let lookalike = "https://\(stub.root).\(stub.otherSite.dropFirst(8))/landing"
        stub.serve(stub.home + "/", .moved(to: lookalike))
        stub.serve(lookalike, .page("hello"))
        #expect(failure(from: stub.home + "/") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked == [stub.home + "/"])
    }

    @Test func refusesARedirectToAnAddressWithoutHTTPS() throws {
        let plain = "http://\(stub.root)/plain"
        stub.serve(stub.home + "/", .moved(to: plain))
        stub.serve(plain, .page("hello"))
        #expect(failure(from: stub.home + "/") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked == [stub.home + "/"])
    }

    @Test func refusesARedirectWithAStatusThatMovesNoAnswer() throws {
        stub.serve(stub.home + "/old", .moved(to: stub.home + "/new", status: 300))
        stub.serve(stub.home + "/new", .page("hello"))
        #expect(failure(from: stub.home + "/old") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked == [stub.home + "/old"])
    }

    @Test func followsThreeRedirects() throws {
        serveChain(of: 3)
        #expect(try answer(from: stub.home + "/step0").address.text == stub.home + "/step3")
        #expect(stub.asked.count == 4)
    }

    @Test func refusesTheFourthRedirectAndNeverAsksItsTarget() throws {
        serveChain(of: 4)
        #expect(failure(from: stub.home + "/step0") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked == (0...3).map { "\(stub.home)/step\($0)" })
    }

    @Test func neverAsksAnAddressOutsideTheSite() throws {
        stub.serve(stub.otherSite + "/page", .page("hello"))
        #expect(failure(from: stub.otherSite + "/page") == .noAnswer(reason: "the server tried to send us somewhere else"))
        #expect(stub.asked.isEmpty)
    }

    @Test func refusesAnAnswerLargerThanTheLimit() throws {
        stub.serve(stub.home + "/large", .body(Data(count: 1_001)))
        stub.serve(stub.home + "/fits", .body(Data(count: 1_000)))
        #expect(failure(from: stub.home + "/large") == .largerThanAllowed)
        #expect(try answer(from: stub.home + "/fits").bytes.count == 1_000)
    }

    @Test func refusesAnAnswerThatSaysItIsLargerThanTheLimit() throws {
        stub.serve(stub.home + "/large", .bodySayingItsLength(Data(), length: 1_001))
        #expect(failure(from: stub.home + "/large") == .largerThanAllowed)
    }

    @Test func refusesAnEmptyAnswer() throws {
        stub.serve(stub.home + "/empty", .body(Data()))
        #expect(failure(from: stub.home + "/empty") == .noAnswer(reason: "the server answered with an error"))
    }

    @Test(arguments: [204, 403, 404, 500])
    func refusesAnAnswerWithAnotherStatusThan200(_ status: Int) throws {
        stub.serve(stub.home + "/page", .status(status))
        #expect(failure(from: stub.home + "/page") == .noAnswer(reason: "the server answered with an error"))
    }

    @Test func aSessionForWebsitesKeepsNoCookiesNoCacheInsistsOnTLS12AndGivesUpAfter45Seconds() {
        let fetcher = HTTPSFetcher(stop: StopRequest(), configuration: StubSite.configuration)
        let session = fetcher.privateSession(within: .forWebsites, reportingTo: Transfer(limit: 1) { _ in })
        defer { session.invalidateAndCancel() }
        let inUse = session.configuration
        #expect(inUse.tlsMinimumSupportedProtocolVersion == .TLSv12)
        #expect(inUse.httpCookieStorage == nil && inUse.httpShouldSetCookies == false)
        #expect(inUse.urlCache == nil && inUse.urlCredentialStorage == nil)
        #expect(inUse.timeoutIntervalForRequest == 20 && inUse.timeoutIntervalForResource == 45)
    }
}

@Suite struct LogoSearchLimitTests {
    final class Shown {
        var lines: [String] = []
    }

    let stub = StubbedSite()
    let shown = Shown()

    private var touchIconPage: String { "<link rel=\"apple-touch-icon\" sizes=\"512x512\" href=\"/big.png\">" }

    private func search() -> (logo: Logo?, problem: String?) {
        let output = Output(line: { [shown] in shown.lines.append($0) }, warning: { _ in })
        do {
            switch try SiteLogoSearch(fetcher: stub.fetcher, output: output).outcome(forSiteAt: stub.home) {
            case .found(let logo): return (logo, nil)
            case .nothingSuitable(let reason): return (nil, reason)
            }
        } catch {
            return (nil, "error: \(error.localizedDescription)")
        }
    }

    private func side(of logo: Logo?) -> Int? {
        logo.flatMap { PNGPicture($0.png) }?.width
    }

    @Test func aPageOfExactly5MegabytesIsRead() throws {
        let padding = String(repeating: " ", count: SiteLogoSearch.largestPage - touchIconPage.utf8.count)
        stub.serve(stub.home + "/", .page(touchIconPage + padding))
        try stub.servePicture(stub.home + "/big.png", side: 512)
        #expect(side(of: search().logo) == 512)
    }

    @Test func aPageOverFiveMegabytesIsNotReadAndOnlyTheUsualIconIsTried() throws {
        let padding = String(repeating: " ", count: SiteLogoSearch.largestPage - touchIconPage.utf8.count + 1)
        stub.serve(stub.home + "/", .page(touchIconPage + padding))
        try stub.servePicture(stub.home + "/big.png", side: 512)
        try stub.servePicture(stub.home + "/apple-touch-icon.png", side: 180)
        #expect(side(of: search().logo) == 180)
        #expect(stub.asked == [stub.home + "/", stub.home + "/apple-touch-icon.png"])
        #expect(shown.lines.contains("The page could not be read. Trying the usual icon address."))
    }

    @Test func aManifestOver256KilobytesIsNotRead() throws {
        let icons = "{\"icons\":[{\"src\":\"/big.png\",\"sizes\":\"512x512\"}],\"pad\":\""
        let small = icons + String(repeating: "x", count: SiteLogoSearch.largestManifest - icons.utf8.count - 2) + "\"}"
        stub.serve(stub.home + "/", .page("<link rel=\"manifest\" href=\"/m.json\">"))
        stub.serve(stub.home + "/m.json", .page(small + " "))
        try stub.servePicture(stub.home + "/big.png", side: 512)
        #expect(search().problem == "no square PNG icon of at least 128 pixels was found on \(stub.root).")
        #expect(!stub.asked.contains(stub.home + "/big.png"))
        stub.serve(stub.home + "/m.json", .page(small))
        #expect(side(of: search().logo) == 512)
    }

    @Test func anIconOverThreeMegabytesIsRefused() throws {
        let picture = try TestPicture.png(width: 256, height: 256)
        stub.serve(stub.home + "/", .page(touchIconPage))
        stub.serve(stub.home + "/big.png", .body(picture + Data(count: SiteLogoSearch.largestIcon - picture.count + 1)))
        #expect(search().logo == nil)
        stub.serve(stub.home + "/big.png", .body(picture + Data(count: SiteLogoSearch.largestIcon - picture.count)))
        #expect(side(of: search().logo) == 256)
    }

    @Test func atMostEightIconsAreFetchedTheLargestDeclaredFirst() throws {
        let links = (1...12).map { "<link rel=\"apple-touch-icon\" sizes=\"\(200 + $0)x\(200 + $0)\" href=\"/\($0).png\">" }
        stub.serve(stub.home + "/", .page(links.joined()))
        try (1...12).forEach { try stub.servePicture("\(stub.home)/\($0).png", side: 64) }
        #expect(search().logo == nil)
        #expect(stub.asked == [stub.home + "/"] + (5...12).reversed().map { "\(stub.home)/\($0).png" })
    }

    @Test func keepsTheLargestPictureThatIsReallySquareWhateverItsLinkDeclares() throws {
        let page = """
            <link rel="apple-touch-icon" sizes="900x900" href="/says900.png">
            <link rel="apple-touch-icon" sizes="200x200" href="/says200.png">
            """
        stub.serve(stub.home + "/", .page(page))
        try stub.servePicture(stub.home + "/says900.png", side: 128)
        try stub.servePicture(stub.home + "/says200.png", side: 400)
        let found = search().logo
        #expect(side(of: found) == 400)
        #expect(found?.note == "400 x 400 pixels, fetched from \(stub.home)/says200.png")
    }

    @Test func aPictureOf127PixelsIsTooSmallAndOneOf128IsTaken() throws {
        stub.serve(stub.home + "/", .page(touchIconPage))
        try stub.servePicture(stub.home + "/big.png", side: 127)
        #expect(search().logo == nil)
        try stub.servePicture(stub.home + "/big.png", side: 128)
        #expect(side(of: search().logo) == 128)
    }

    @Test func theSameAddressIsFetchedOnlyOnce() throws {
        stub.serve(stub.home + "/", .page(touchIconPage + touchIconPage + "<link rel=\"manifest\" href=\"/m.json\">"))
        stub.serve(stub.home + "/m.json", .page("{\"icons\":[{\"src\":\"/big.png\",\"sizes\":\"512x512\"}]}"))
        try stub.servePicture(stub.home + "/big.png", side: 512)
        #expect(side(of: search().logo) == 512)
        #expect(stub.asked.filter { $0.hasSuffix("/big.png") }.count == 1)
    }

    @Test func aManifestThatMovedIsReadAgainstItsNewAddress() throws {
        stub.serve(stub.home + "/", .page("<link rel=\"manifest\" href=\"/m.json\">"))
        stub.serve(stub.home + "/m.json", .moved(to: stub.withWWW + "/app/m.json"))
        stub.serve(stub.withWWW + "/app/m.json", .page("{\"icons\":[{\"src\":\"big.png\",\"sizes\":\"512x512\"}]}"))
        try stub.servePicture(stub.withWWW + "/app/big.png", side: 512)
        #expect(search().logo?.note == "512 x 512 pixels, fetched from \(stub.withWWW)/app/big.png")
    }
}
