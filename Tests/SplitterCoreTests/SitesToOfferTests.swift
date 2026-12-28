import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct SitesToOfferTests {
    private func offered(_ link: String, under ruled: String? = nil) throws -> [String] {
        let address = try #require(URL(string: link))
        let clicked = try #require(ClickedSite(address))
        return SitesToOffer.list(for: clicked, under: try ruled.map { try SitePattern($0) }).map(\.text)
    }

    @Test(arguments: [("https://example.com/a/b?c=d#e", ["example.com"]), ("https://WWW.example.com/", ["example.com"]),
                      ("https://chat.example.com/a", ["chat.example.com"]), ("https://github.com/", ["github.com"]),
                      ("https://github.com/acme-org/repo/pull/1", ["github.com/acme-org", "github.com"]),
                      ("https://www.github.com/acme-org", ["github.com/acme-org", "github.com"]),
                      ("https://gist.github.com/acme-org", ["gist.github.com"])])
    func aSiteIsAWholeHostAndTheOrganisationComesFirstWhereThePathNamesOne(_ link: String, _ sites: [String]) throws {
        #expect(try offered(link) == sites)
    }

    @Test(arguments: ["http://localhost:3000/a", "https://github.com/acme-org/..%2Fother"])
    func nothingIsOfferedWhereARuleWouldNotWork(_ link: String) throws {
        #expect(try offered(link).isEmpty)
    }

    @Test func anOrganisationThatCannotBeInARuleLeavesOnlyTheHost() throws {
        #expect(try offered("https://github.com/a%20b/repo") == ["github.com"])
    }

    @Test func belowARuleOnlyNarrowerSitesAndTheSiteOfThatRuleAreOffered() throws {
        let link = "https://github.com/acme-org/repo"
        #expect(try offered(link, under: "github.com") == ["github.com/acme-org", "github.com"])
        #expect(try offered(link, under: "github.com/acme-org") == ["github.com/acme-org"])
        #expect(try offered(link, under: "github.com/acme-org/repo") == ["github.com/acme-org/repo"])
        #expect(try offered("https://chat.example.com/a", under: "example.com") == ["chat.example.com", "example.com"])
    }
}

@Suite struct AlwaysOpenTests {
    private func rules(after stored: [String], always site: String, above ruled: String? = nil) throws -> [String] {
        let scene = try ProfileScene()
        defer { scene.remove() }
        let settings = RouterSettings(folder: scene.locations.router)
        try scene.write(stored.map { "site\t\($0)\n" }.joined(), to: scene.locations.router.appendingPathComponent("rules"))
        try settings.alwaysOpen(try SitePattern(site), in: try scene.name("Lab"),
                                above: try ruled.map { try SitePattern($0) })
        return settings.rules.map { String($0.line.dropFirst(5)) }
    }

    @Test func aNewSiteComesLastSoItHidesNoOtherRule() throws {
        #expect(try rules(after: ["github.com/acme-org\tWork"], always: "github.com")
            == ["github.com/acme-org\tWork", "github.com\tLab"])
    }

    @Test func aNarrowerSiteComesRightAboveTheRuleThatTookTheLink() throws {
        #expect(try rules(after: ["example.com\tWork", "github.com\tWork\tPersonal"], always: "github.com/acme-org",
                          above: "github.com")
            == ["example.com\tWork", "github.com/acme-org\tLab", "github.com\tWork\tPersonal"])
    }

    @Test func theRuleThatTookTheLinkKeepsItsPlaceAndGetsTheOneProfile() throws {
        #expect(try rules(after: ["github.com\tWork\tPersonal", "example.com\tWork"], always: "github.com",
                          above: "github.com") == ["github.com\tLab", "example.com\tWork"])
    }

    @Test func theSameSiteBelowTheRuleThatTookTheLinkMovesRightAboveIt() throws {
        #expect(try rules(after: ["example.com\tWork", "github.com\tWork\tPersonal", "github.com/acme-org\tWork"],
                          always: "github.com/acme-org", above: "github.com")
            == ["example.com\tWork", "github.com/acme-org\tLab", "github.com\tWork\tPersonal"])
    }

    @Test func aSkippedRuleForTheSameSiteMovesToTheEndSoItHidesNoOtherRule() throws {
        #expect(try rules(after: ["example.com\tGone", "chat.example.com\tWork"], always: "example.com")
            == ["chat.example.com\tWork", "example.com\tLab"])
    }

    @Test func aFileWithALineThatCannotBeReadIsLeftAlone() throws {
        #expect(throws: Problem.self) { try rules(after: ["not a site\tWork"], always: "example.com") }
    }
}
