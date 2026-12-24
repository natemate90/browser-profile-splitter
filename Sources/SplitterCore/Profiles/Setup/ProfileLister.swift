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
        Files.names(in: locations.appCopies).compactMap { name in
            Browser.allCases.lazy.compactMap { $0.profile(namedBy: name) }.first?.text
        }
    }

    private var dataFolderNames: [String] {
        Files.names(in: locations.profileData)
            .filter { Files.isFolderNotLink(locations.profileData.appendingPathComponent($0)) }
    }

    private func summary(of profile: ProfileName, hasLauncher: Bool) -> ProfileSummary {
        let browser = locations.browser(of: profile)
        let copy = locations.appCopy(of: profile, browser: browser)
        let hasCopy = Files.isFolderNotLink(copy)
        let missing: [ProfilePart?] = [
            hasLauncher ? nil : .launcher,
            hasCopy ? nil : .appCopy,
            Files.isFolderNotLink(locations.data(of: profile)) ? nil : .dataFolder,
        ]
        let version = Version.ofApp(at: copy)
        let icon = Files.isFileNotLink(locations.icon(of: profile)) ? locations.icon(of: profile) : nil
        return ProfileSummary(name: profile, browser: browser, appVersion: version?.description,
                              isRunning: hasCopy && apps.isRunning(copy), missingParts: missing.compactMap { $0 },
                              colour: IconColour.stored(in: locations.colour(of: profile)),
                              label: IconLabel.stored(in: locations.label(of: profile)),
                              icon: icon,
                              hasLogo: Files.isFileNotLink(locations.logo(of: profile)),
                              iconChanged: icon.flatMap(Files.lastChange),
                              copyState: copyState(of: profile, browser, on: version))
    }

    private func copyState(of profile: ProfileName, _ browser: Browser, on version: Version?) -> CopyState {
        if isBeingReplaced(profile) { return .beingReplaced }
        let newest = CopySource.newestFirst(of: browser, in: locations).first?.version
        guard let newest, Version.isNewer(newest, than: version) else { return .current }
        return .updateReady(version: newest.description)
    }

    private func isBeingReplaced(_ profile: ProfileName) -> Bool {
        Files.names(in: locations.appCopies)
            .compactMap { locations.makerOfIncomingCopy($0, of: profile) }
            .contains(where: apps.isAlive)
    }
}
