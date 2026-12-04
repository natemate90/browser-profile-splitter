import Foundation

public enum Brave {
    public static let bundleIdentifier = "com.brave.Browser"

    public static func shortVersion(ofAppVersion text: String) -> String {
        BraveVersion(text)?.announcedAs ?? text
    }
    static let teamIdentifier = "KL8N8XSYF4"
    static let appFileName = "Brave Browser.app"
    static let diskImageFileName = "Brave-Browser-arm64.dmg"
    static let withoutOwnUpdater = "--disable-brave-update"

    static let versionAddress = "https://versions.brave.com/latest/release-macos-arm64.version"
    static let feedAddress = "https://updates.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/appcast.xml"
    static let downloadHost = "updates-cdn.bravesoftware.com"

    static let gatekeeperSource = "source=Notarized Developer ID"
    static let gatekeeperOriginStart = "origin=Developer ID Application: "
    static let gatekeeperOriginEnd = " (\(teamIdentifier))"

    static let developerIDApp = SigningRequirement.developerID(identifier: bundleIdentifier, team: teamIdentifier,
                                                               isCheckedStrictly: false)
    static let notarizedApp = SigningRequirement(
        text: SigningRequirement.allOf([developerIDApp.text, notarized]), isCheckedStrictly: false)
    static let notarizedDiskImage = SigningRequirement(
        text: SigningRequirement.allOf([SigningRequirement.applesRoot]
            + SigningRequirement.signedWithDeveloperID(of: teamIdentifier) + [notarized]),
        isCheckedStrictly: true)

    static func downloadAddress(ofBuild build: String) -> String {
        "https://\(downloadHost)/sparkle/Brave-Browser/stable-arm64/\(build)/\(diskImageFileName)"
    }

    static func isAnnouncedVersion(_ text: String) -> Bool {
        text.wholeMatch(of: #/[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}/#) != nil
    }

    static func isBuildNumber(_ text: String) -> Bool {
        text.wholeMatch(of: #/[0-9]{1,6}\.[0-9]{1,6}/#) != nil
    }

    private static let notarized = "notarized"
}

struct BraveVersion: Equatable, CustomStringConvertible {
    let description: String
    let number: Version

    init?(_ text: String) {
        guard text.wholeMatch(of: #/[0-9]{1,6}(\.[0-9]{1,6}){3}/#) != nil, let number = Version(text) else { return nil }
        self.description = text
        self.number = number
    }

    var announcedAs: String {
        description.split(separator: ".").dropFirst().joined(separator: ".")
    }

    static func ofApp(at app: URL) -> BraveVersion? {
        InfoPlist.text("CFBundleShortVersionString", ofApp: app).flatMap(BraveVersion.init)
    }

    static func buildNumber(ofApp app: URL) -> String? {
        InfoPlist.text("CFBundleVersion", ofApp: app).flatMap { Brave.isBuildNumber($0) ? $0 : nil }
    }
}
