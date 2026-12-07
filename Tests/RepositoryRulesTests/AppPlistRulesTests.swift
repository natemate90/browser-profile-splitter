import Foundation
import Testing

@Suite struct AppPlistRulesTests {
    static let updaterSwitches: [String: Bool] = [
        "SUEnableAutomaticChecks": true,
        "SUAllowsAutomaticUpdates": false,
        "SURequireSignedFeed": true,
        "SUVerifyUpdateBeforeExtraction": true,
        "SUShowReleaseNotes": false,
    ]

    private func plist() throws -> [String: Any] {
        let data = try Data(contentsOf: Repository.root.appendingPathComponent("packaging/Info.plist"))
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func theUpdaterSwitchesAreSetAsDecided() throws {
        let plist = try plist()
        for (key, wanted) in AppPlistRulesTests.updaterSwitches.sorted(by: { $0.key < $1.key }) {
            #expect(plist[key] as? Bool == wanted, "packaging/Info.plist: \(key) must be \(wanted).")
        }
        #expect(plist["SUSignedFeedFailureExpirationInterval"] as? Int == 0,
                "packaging/Info.plist: SUSignedFeedFailureExpirationInterval must be 0, so a feed that fails its check is never trusted.")
    }

    @Test func theFeedIsAnHTTPSAddressThatTheAppAlsoShows() throws {
        let feed = try #require(plist()["SUFeedURL"] as? String, "packaging/Info.plist must set SUFeedURL.")
        #expect(URL(string: feed)?.scheme == "https", "packaging/Info.plist: SUFeedURL must be an https address.")
        let shown = Repository.files(under: ["Sources"]).flatMap(Repository.lines).contains { $0.text.contains("\"\(feed)\"") }
        #expect(shown, "The app must show the same feed address that packaging/Info.plist sets.")
    }

    @Test func thePublicKeyIsSet() throws {
        let key = try plist()["SUPublicEDKey"] as? String ?? ""
        #expect(!key.isEmpty, "packaging/Info.plist: SUPublicEDKey must hold the public key that generate_keys prints.")
    }
}
