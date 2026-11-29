import Foundation

struct ProfileLister {
    let locations: Locations
    let apps: Apps

    var summaries: [ProfileSummary] {
        let withLauncher = Set(launcherNames)
        let names = withLauncher.union(appCopyNames).union(dataFolderNames).sorted()
        return names.compactMap { ProfileName($0) }.map { summary(of: $0, hasLauncher: withLauncher.contains($0.text)) }
    }

    private var launcherNames: [String] {
        entries(of: locations.launchers).compactMap { name in
            LauncherApp(app: locations.launchers.appendingPathComponent(name, isDirectory: true)).profile?.text
        }
    }

    private var appCopyNames: [String] {
        entries(of: locations.appCopies).compactMap { ProfileName(appFileName: $0)?.text }
    }

    private var dataFolderNames: [String] {
        entries(of: locations.profileData).filter { Files.isFolderNotLink(locations.profileData.appendingPathComponent($0)) }
    }

    private func entries(of folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    private func summary(of profile: ProfileName, hasLauncher: Bool) -> ProfileSummary {
        let copy = locations.appCopy(of: profile)
        let hasCopy = Files.isFolderNotLink(copy)
        let missing: [ProfilePart?] = [
            hasLauncher ? nil : .launcher,
            hasCopy ? nil : .appCopy,
            Files.isFolderNotLink(locations.data(of: profile)) ? nil : .dataFolder,
        ]
        return ProfileSummary(name: profile, braveVersion: Version.ofApp(at: copy)?.description,
                              isRunning: hasCopy && apps.isRunning(copy), missingParts: missing.compactMap { $0 })
    }
}
