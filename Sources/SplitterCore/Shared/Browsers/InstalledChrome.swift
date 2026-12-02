import Foundation

struct InstalledChrome {
    let locations: Locations
    let verifier: SignatureVerifier

    var app: URL { locations.installedChrome }

    var isSignedAsChrome: Bool {
        let chrome = CodeSigner(team: Chrome.teamIdentifier, identifier: Chrome.bundleIdentifier)
        return Files.isFolderNotLink(app) && InfoPlist.text("CFBundleIdentifier", ofApp: app) == Chrome.bundleIdentifier
            && verifier.signer(of: app) == chrome
    }

    var version: String? {
        InfoPlist.text(Chrome.versionKey, ofApp: app).flatMap { Chrome.isVersion($0) ? $0 : nil }
    }
}
