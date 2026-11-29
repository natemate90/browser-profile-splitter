import Foundation
import Testing
@testable import LinkRouter

@Suite struct LinkTests {
    @Test(arguments: [
        ("https://example.com/path?token=secret#part", "https://example.com"),
        ("http://Example.com:8080/a", "http://Example.com"),
        ("HTTPS://example.com", "https://example.com"),
        ("  https://example.com/a\n", "https://example.com"),
        ("https://user:password@example.com/private", "https://example.com"),
        ("file:///tmp/notes/page.html", "file://"),
    ])
    func acceptsWebAndFileLinksAndSummarisesThemAsSchemeAndHostOnly(_ raw: String, _ summary: String) throws {
        let link = try #require(Link(raw))
        #expect(link.summary == summary)
        #expect(link.text == raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @Test(arguments: ["", "   ", "example.com", "mailto:someone@example.com", "javascript:alert(1)", "ftp://example.com/a",
                      "https://", "https:///path", "brave://settings", "file:relative/path", "x-apple.systempreferences:"])
    func dropsEverythingElse(_ raw: String) {
        #expect(Link(raw) == nil)
    }

    @Test func dropsALinkLongerThanTheLimit() {
        #expect(Link("https://example.com/" + String(repeating: "a", count: 65536)) == nil)
        #expect(Link("https://example.com/" + String(repeating: "a", count: 60000)) != nil)
    }

    @Test func theSummaryNeverHoldsThePathTheQueryOrTheLogin() throws {
        let link = try #require(Link("https://user:password@example.com/private/path?token=secret#fragment"))
        for secret in ["private", "path", "token", "secret", "fragment", "user", "password", "?", "#", "@"] {
            #expect(!link.summary.contains(secret))
        }
    }

    @Test func aHostIsCutToPlainCharactersAndALengthLimit() {
        #expect(Link.safe("exa mple\".com\n=x", limit: 253) == "example.comx")
        #expect(Link.safe(String(repeating: "a", count: 300), limit: 253).count == 253)
        #expect(Link.safe("[::1]:8080", limit: 253) == "[::1]:8080")
    }

    @Test(arguments: [("mailto:someone@example.com", "mailto"), ("JavaScript:alert(1)", "javascript"),
                      ("no scheme here", "none"), ("bad scheme://x", "none"), ("", "none"),
                      ("averyveryverylongschemename:x", "none"), ("1abc:x", "none")])
    func ofADroppedLinkOnlyTheSchemeIsNamed(_ raw: String, _ scheme: String) {
        #expect(Link.schemeOnly(raw) == scheme)
    }
}
