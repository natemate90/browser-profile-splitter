import Foundation

struct InstalledLaunchers {
    let locations: Locations

    var apps: [URL] {
        Files.names(in: locations.launchers).filter { $0.hasSuffix(".app") && $0 != RouterApp.fileName }
            .map { locations.launchers.appendingPathComponent($0, isDirectory: true) }
    }

    var launchers: [LauncherApp] {
        apps.map(LauncherApp.init).filter { $0.profile != nil }
    }

    var strangersNamedLikeLaunchers: [URL] {
        apps.filter { $0.lastPathComponent.hasPrefix(Brave.profileAppNameStart) && LauncherApp(app: $0).profile == nil }
    }

    func launchers(of profile: ProfileName) -> [LauncherApp] {
        launchers.filter { $0.profile == profile }
    }

    func app(sharingTheIdentifierOf profile: ProfileName) -> URL? {
        apps.first { LauncherApp(app: $0).identifier == LauncherIdentifier.of(profile) }
    }
}
