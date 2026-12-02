import Foundation

struct CopySource {
    let app: URL
    let version: Version

    static func newestFirst(of browser: Browser, in locations: Locations) -> [CopySource] {
        switch browser {
        case .brave: return newestBraveFirst(in: locations)
        case .chrome: return [installedApp(at: locations.installedChrome)].compactMap { $0 }
        }
    }

    private static func newestBraveFirst(in locations: Locations) -> [CopySource] {
        let master = Files.isOwnFolderNotLink(locations.masterApp) ? source(at: locations.masterApp) : nil
        let installed = installedApp(at: locations.installedBrave)
        if let master, let installed, installed.version > master.version {
            return [installed, master]
        }
        return [master, installed].compactMap { $0 }
    }

    private static func installedApp(at app: URL) -> CopySource? {
        Files.isFolderNotLink(app) ? source(at: app) : nil
    }

    private static func source(at app: URL) -> CopySource? {
        Version.ofApp(at: app).map { CopySource(app: app, version: $0) }
    }
}
