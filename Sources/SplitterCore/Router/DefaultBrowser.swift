import AppKit

public enum DefaultBrowserState: Equatable {
    case router
    case anotherBrowser
    case unknown
}

protocol WebLinkOpeners {
    func app(opening address: URL) -> URL?
}

struct WorkspaceWebLinkOpeners: WebLinkOpeners {
    func app(opening address: URL) -> URL? {
        NSWorkspace.shared.urlForApplication(toOpen: address)
    }
}

struct DefaultBrowser {
    static let addresses = ["http://example.com/", "https://example.com/"]

    let locations: Locations
    let openers: WebLinkOpeners

    var state: DefaultBrowserState {
        let found = DefaultBrowser.addresses.compactMap(URL.init(string:)).map(appWithIdentifier)
        if found.contains(where: isRouter) { return .router }
        return found.allSatisfy { $0 != nil } ? .anotherBrowser : .unknown
    }

    private func appWithIdentifier(opening address: URL) -> URL? {
        guard let app = openers.app(opening: address), Files.isFolder(app),
              InfoPlist.text("CFBundleIdentifier", ofApp: app) != nil else { return nil }
        return app
    }

    private func isRouter(_ app: URL?) -> Bool {
        guard let app else { return false }
        return app.standardizedFileURL.path == locations.routerApp.path
            || InfoPlist.text("CFBundleIdentifier", ofApp: app) == RouterApp.bundleIdentifier
    }
}
