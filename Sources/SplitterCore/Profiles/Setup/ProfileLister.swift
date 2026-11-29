import Foundation

struct ProfileLister {
    let locations: Locations
    let apps: Apps

    var summaries: [ProfileSummary] {
        let withLauncher = Set(InstalledLaunchers(locations: locations).launchers.compactMap(\.profile?.text))
        let names = withLauncher.union(appCopyNames).union(dataFolderNames).sorted()
        return names.compactMap { ProfileName($0) }.map { summary(of: $0, hasLauncher: withLauncher.contains($0.text)) }
    }

    private var appCopyNames: [String] {
        Files.names(in: locations.appCopies).compactMap { ProfileName(appFileName: $0)?.text }
    }

    private var dataFolderNames: [String] {
        Files.names(in: locations.profileData)
            .filter { Files.isFolderNotLink(locations.profileData.appendingPathComponent($0)) }
    }

    private func summary(of profile: ProfileName, hasLauncher: Bool) -> ProfileSummary {
        let copy = locations.appCopy(of: profile)
        let hasCopy = Files.isFolderNotLink(copy)
        let missing: [ProfilePart?] = [
            hasLauncher ? nil : .launcher,
            hasCopy ? nil : .appCopy,
            Files.isFolderNotLink(locations.data(of: profile)) ? nil : .dataFolder,
        ]
        let icon = locations.icon(of: profile)
        return ProfileSummary(name: profile, braveVersion: Version.ofApp(at: copy)?.description,
                              isRunning: hasCopy && apps.isRunning(copy), missingParts: missing.compactMap { $0 },
                              colour: IconColour.stored(in: locations.colour(of: profile)),
                              label: IconLabel.stored(in: locations.label(of: profile)),
                              icon: Files.isFileNotLink(icon) ? icon : nil,
                              hasLogo: Files.isFileNotLink(locations.logo(of: profile)))
    }
}
