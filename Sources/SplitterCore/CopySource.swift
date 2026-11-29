import Foundation

struct CopySource {
    let app: URL
    let version: Version

    static func newestFirst(in locations: Locations) -> [CopySource] {
        let master = Files.isOwnFolderNotLink(locations.masterApp) ? source(at: locations.masterApp) : nil
        let installed = Files.isFolderNotLink(locations.installedBrave) ? source(at: locations.installedBrave) : nil
        if let master, let installed, installed.version > master.version {
            return [installed, master]
        }
        return [master, installed].compactMap { $0 }
    }

    private static func source(at app: URL) -> CopySource? {
        Version.ofApp(at: app).map { CopySource(app: app, version: $0) }
    }
}
