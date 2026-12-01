import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

private func refusal<Outcome>(_ work: () throws -> Outcome) -> String? {
    do {
        _ = try work()
        return nil
    } catch {
        return error.localizedDescription
    }
}

@Suite struct SitePatternTests {
    private func match(_ pattern: String, _ link: String) throws -> SiteMatch {
        guard let address = URL(string: link), let site = ClickedSite(address) else { return .no }
        return try SitePattern(pattern).match(site)
    }

    private func matches(_ pattern: String, _ link: String) throws -> Bool {
        try match(pattern, link) == .yes
    }

    @Test(arguments: ["https://example.com", "http://EXAMPLE.com/", "https://example.com./a", "https://chat.example.com/a",
                      "https://a.b.example.com", "https://example.com:8443/a", "https://user:password@example.com/a",
                      "https://example.com?tab=1", "https://example.com#part", "https://example.com/a/..%2Fb",
                      "https://my_team.example.com/"])
    func aHostMatchesItselfAndItsSubdomains(_ link: String) throws {
        #expect(try matches("example.com", link))
    }

    @Test(arguments: ["https://evilgithub.com/", "https://github.com.example.com/", "https://github.com@example.com/",
                      "https://github.com:pass@example.com/", "https://github.com../", "https://github.co/",
                      "https://example.com/github.com", "https://example.com/?to=https://github.com/",
                      "https://example.com/#https://github.com/", "https://[::1]/", "https://com/",
                      "file:///github.com/a", "ftp://github.com/a"])
    func aLookalikeHostDoesNotMatch(_ link: String) throws {
        #expect(try !matches("github.com", link))
    }

    @Test func aSubdomainRuleDoesNotMatchItsParentOrASibling() throws {
        #expect(try matches("chat.example.com", "https://chat.example.com/"))
        #expect(try !matches("chat.example.com", "https://example.com/"))
        #expect(try !matches("chat.example.com", "https://mail.example.com/"))
        #expect(try !matches("chat.example.com", "https://evilchat.example.com/"))
    }

    @Test(arguments: ["/acme-org", "/acme-org/", "/acme-org/repo", "/acme-org?tab=1", "/acme-org#part", "/./acme-org",
                      "/other/../acme-org/repo", "/other/%2E%2e/acme-org", "/acme%2Dorg/repo",
                      "/acme-org/repo/tree/one%2Ftwo", "/acme-org/repo/..", "/../acme-org",
                      "/acme-org/wiki/100%25-coverage", "/acme-org/100%25", "/acme-org/%25ab", "/acme-org/a%2520b",
                      "/100%25/../acme-org"])
    func aPathMatchesItselfAndWhatIsBelowIt(_ path: String) throws {
        #expect(try matches("github.com/acme-org", "https://github.com" + path))
    }

    @Test(arguments: ["", "/", "/acme-org2", "/acme", "/Acme-Org", "/other/acme-org", "//acme-org", "/acme-org%2Frepo",
                      "/?to=/acme-org", "/#/acme-org"])
    func anotherPathDoesNotMatch(_ path: String) throws {
        #expect(try !matches("github.com/acme-org", "https://github.com" + path))
    }

    @Test(arguments: ["/acme-org/../other", "/acme-org/..", "/acme-org/repo/../../other", "/acme-org/%2e%2e/other",
                      "/acme-org/.%2E/other", "/acme-org/%2E./other", "/acme-org/./../other"])
    func aPathThatLeavesTheRuleThroughDotStepsDoesNotMatch(_ path: String) throws {
        #expect(try !matches("github.com/acme-org", "https://github.com" + path))
    }

    @Test(arguments: ["/acme-org/..%2Fother", "/acme-org/%2e%2e%2fother", "/acme-org/..%5Cother",
                      "/acme-org/%252e%252e/other", "/acme-org/..;/other", "/acme-org/%FF",
                      "/acme-org/a%252Fb", "/acme-org/a%25255Cb", "/acme-org/..%252Fother%25",
                      "/acme-org/%25%2532%2565%25%2532%2565/other", "/acme-org/..%2F%CC%81other",
                      "/acme-org/..%253B/other"])
    func aPathThatLeavesTheRuleInAHiddenWayIsUnclear(_ path: String) throws {
        #expect(try match("github.com/acme-org", "https://github.com" + path) == .unclear)
    }

    @Test(arguments: ["/x/..%2Fother/acme-org/repo", "/x/..%2F/acme-org/repo", "/x/..%5Cother/acme-org/repo",
                      "/x/..%5C/acme-org/repo", "/x/%252e%252e/acme-org/repo", "/x/%25252e%25252e/acme-org/repo",
                      "/x/..%252Fother/acme-org/repo", "/x/..%255Cother/acme-org/repo", "/x/..;/acme-org/repo",
                      "/x/..;a=b/acme-org/repo", "/x/..%3B/acme-org/repo", "/x/..%253B/acme-org/repo"])
    func aPathThatEntersTheRuleInAHiddenWayIsUnclear(_ path: String) throws {
        #expect(try match("github.com/acme-org", "https://github.com" + path) == .unclear)
    }

    @Test func decodingEndsHoweverOftenAPathWasEncoded() throws {
        let start = "https://github.com/acme-org/%" + String(repeating: "25", count: 20_000)
        #expect(try match("github.com/acme-org", start + "2e") == .unclear)
        #expect(try match("github.com/acme-org", start + "-coverage") == .unclear)
    }

    @Test(arguments: [("github.com/acme-org", "github.com/acme-org"),
                      ("https://GitHub.com/Acme-Org/", "github.com/Acme-Org"), ("HTTP://example.com/", "example.com"),
                      (" example.com. ", "example.com"), ("example.com/a%20b/c", "example.com/a%20b/c")])
    func aTypedOrPastedSiteIsStoredAsItsHostAndPath(_ typed: String, _ stored: String) throws {
        #expect(try SitePattern(typed).text == stored)
        #expect(try SitePattern(stored) == SitePattern(typed))
    }

    @Test(arguments: [("", "type a site"), ("https://", "type a site"), ("example.com/a b", "spaces"),
                      ("example.com/a\tb", "spaces"), ("exa\u{7}mple.com", "control characters"),
                      ("*.example.com", "wildcards"), ("example.com/*", "wildcards"), ("example.com?tab=1", "query"),
                      ("example.com/a#part", "fragment"), ("ftp://example.com", "only http and https"),
                      ("someone@example.com", "user name"), ("https://user:password@example.com/", "user name"),
                      ("example.com:8080/a", "port"), ("localhost/a", "host name"), ("/acme-org", "host name"),
                      ("-.example.com", "host name"), ("example.com..", "host name"), ("example.com//a", "the path"),
                      ("example.com/a/../b", "the path"), ("example.com/%2e", "the path"),
                      ("example.com/%zz", "the path"), ("example.com/a\\b", "the path")])
    func anythingElseIsRefusedWithItsReason(_ typed: String, _ reason: String) {
        #expect(refusal { try SitePattern(typed) }?.contains(reason) == true)
    }
}

@Suite struct SiteRuleTests {
    let scene: ProfileScene
    let settings: RouterSettings
    let file: URL

    init() throws {
        scene = try ProfileScene()
        settings = RouterSettings(folder: scene.locations.router)
        file = scene.locations.router.appendingPathComponent("rules")
    }

    private func rule(_ site: String, _ names: String...) throws -> SiteRule {
        try SiteRule(site: SitePattern(site), profiles: names.map { try scene.name($0) })
    }

    @Test func aLineHoldsTheKindTheSiteAndOneOrMoreProfiles() throws {
        defer { scene.remove() }
        let line = "site\tgithub.com/acme-org\tWork\tClient A"
        let expected = try rule("github.com/acme-org", "Work", "Client A")
        #expect(SiteRule(line: line) == expected && expected.line == line)
        #expect(ProfileName("Work\tPersonal") == nil)
    }

    @Test(arguments: ["site\texample.com", "site\texample.com\t", "site\texample.com\tWork\tWork",
                      "site\texample.com\tWork\t../Work", "site\texample.com\t\tWork", "app\texample.com\tWork",
                      "Site\texample.com\tWork", "site example.com Work", "site\t*.example.com\tWork", "site"])
    func aBadLineOrAnUnknownKindIsNoRule(_ line: String) {
        defer { scene.remove() }
        #expect(SiteRule(line: line) == nil)
    }

    @Test func aRuleNeedsAProfileAndNamesEachOnlyOnce() throws {
        defer { scene.remove() }
        #expect(refusal { try rule("example.com") } == "a rule needs at least one profile.")
        #expect(refusal { try rule("example.com", "Work", "Work") } == "a rule can name each profile only once.")
    }

    @Test func rulesAreStoredInOrderAndReadBack() throws {
        defer { scene.remove() }
        let rules = [try rule("github.com/acme-org", "Work"), try rule("example.com", "Personal", "Client A")]
        try settings.setRules(rules, replacing: [])
        #expect(scene.text(of: file) == "site\tgithub.com/acme-org\tWork\nsite\texample.com\tPersonal\tClient A\n")
        #expect(settings.rules == rules && settings.rulesProblem == nil && scene.permissions(of: file) == 0o600)
        try settings.setRules([], replacing: rules)
        #expect(settings.rules.isEmpty && !scene.exists(file))
    }

    @Test func linesThatCannotBeReadAreSkippedAndAChangeNeverDeletesThem() throws {
        defer { scene.remove() }
        let text = "app\tcom.example.app\tWork\n\nsite\texample.com\tWork\nnot a rule\n"
        try scene.write(text, to: file)
        let readable = [try rule("example.com", "Work")]
        #expect(settings.rules == readable)
        #expect(refusal { try settings.setRules([], replacing: readable) }?.contains("some lines in") == true)
        #expect(scene.text(of: file) == text)
    }

    @Test func emptyLinesAloneDoNotStopAChange() throws {
        defer { scene.remove() }
        try scene.write("\nsite\texample.com\tWork\n\n", to: file)
        #expect(settings.rulesProblem == nil)
        try settings.setRules([], replacing: [try rule("example.com", "Work")])
        #expect(!scene.exists(file))
    }

    @Test func aFileThatIsTooLargeOrALinkIsNotReadAndNotReplaced() throws {
        defer { scene.remove() }
        let added = [try rule("example.com", "Work")]
        let large = "site\texample.com\tWork\n" + String(repeating: "\n", count: 1_048_576)
        try scene.write(large, to: file)
        #expect(settings.rules.isEmpty)
        #expect(refusal { try settings.setRules(added, replacing: []) }?.contains("cannot be read") == true)
        #expect(scene.text(of: file) == large)
        try FileManager.default.removeItem(at: file)
        let target = scene.outside.appendingPathComponent("rules")
        try scene.write("site\texample.com\tWork\n", to: target)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        #expect(settings.rules.isEmpty)
        #expect(refusal { try settings.setRules(added, replacing: []) }?.contains("cannot be read") == true)
        #expect(scene.text(of: target) == "site\texample.com\tWork\n")
    }

    @Test func rulesThatChangedSinceTheyWereShownAreNotReplaced() throws {
        defer { scene.remove() }
        let stored = [try rule("example.com", "Work")]
        try settings.setRules(stored, replacing: [])
        #expect(refusal { try settings.setRules([], replacing: []) }?.contains("changed in the meantime") == true)
        #expect(settings.rules == stored)
    }

    @Test func aRuleThatWouldNameAnotherProfileWhenItIsReadBackIsRefused() throws {
        defer { scene.remove() }
        let stored = [try rule("example.com", "Work ", "Work")]
        try settings.setRules(stored, replacing: [])
        #expect(settings.rules == stored)
        let changed = [try rule("example.com", "Work ")]
        #expect(refusal { try settings.setRules(changed, replacing: stored) }?.contains("ends with a space") == true)
        #expect(settings.rules == stored)
    }

    @Test func aRulesFileOfExactlyOneMegabyteIsWrittenAndReadAndOneByteMoreIsNeither() throws {
        defer { scene.remove() }
        let path = String(repeating: "a", count: 1001)
        let rules = Array(repeating: try rule("example.com/" + path, "Work"), count: 1024)
        let tooMany = Array(rules.dropLast()) + [try rule("example.com/a" + path, "Work")]
        #expect(refusal { try settings.setRules(tooMany, replacing: []) }
            == "rules would be larger than 1048576 bytes.")
        #expect(!scene.exists(file))
        try settings.setRules(rules, replacing: [])
        #expect(Files.size(of: file) == 1_048_576)
        #expect(settings.rules == rules && settings.rulesProblem == nil)
        try scene.write((scene.text(of: file) ?? "") + "\n", to: file)
        #expect(settings.rules.isEmpty && settings.rulesProblem?.contains("cannot be read") == true)
    }
}
