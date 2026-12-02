import Foundation

public struct RouterPlaces {
    public let folder: URL
    public let appCopies: URL
    public let installedBrave: URL
    private let locations: Locations

    public static var ofCurrentUser: RouterPlaces {
        RouterPlaces(locations: .ofCurrentUser)
    }

    init(locations: Locations) {
        self.locations = locations
        folder = locations.router
        appCopies = locations.appCopies
        installedBrave = locations.installedBrave
    }

    public var log: URL { folder.appendingPathComponent("router.log") }
    public var earlierLog: URL { folder.appendingPathComponent("router.log.1") }
    public var lastClick: URL { folder.appendingPathComponent("last-click") }
    public var lastUsed: URL { folder.appendingPathComponent("last-used") }
    public var settings: RouterSettings { RouterSettings(folder: folder) }

    public var hasInstalledBrave: Bool { Files.isFolderNotLink(installedBrave) }

    public var installedProfiles: [ProfileName] {
        Files.names(in: appCopies).compactMap(Browser.brave.profile(namedBy:)).filter(hasAppCopyAndOwnData)
    }

    public func appCopy(of profile: ProfileName) -> URL {
        locations.appCopy(of: profile, browser: .brave)
    }

    public func dataFolder(of profile: ProfileName) -> URL {
        locations.data(of: profile)
    }

    public func icon(of profile: ProfileName) -> URL {
        locations.icon(of: profile)
    }

    public func hasAppCopyAndOwnData(of profile: ProfileName) -> Bool {
        Files.isFolderNotLink(appCopy(of: profile)) && Files.isOwnFolderNotLink(dataFolder(of: profile))
    }
}
