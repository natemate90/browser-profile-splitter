import Foundation

struct ProfileLister {
    private struct CopiesSeen {
        let newestToCopyFrom: [Browser: Version]
        let namesInCopiesFolder: [String]
        let placesTheDockOpens: Set<String>
    }

    let locations: Locations
    let apps: Apps
    let icons: IconApplier
    let dock: Dock

    var summaries: [ProfileSummary] {
        let withLauncher = Set(InstalledLaunchers(locations: locations).launchers.compactMap(\.profile?.text))
        let names = withLauncher.union(appCopyNames).union(dataFolderNames).sorted()
        let seen = copiesSeen
        return names.compactMap { ProfileName($0) }
            .map { summary(of: $0, hasLauncher: withLauncher.contains($0.text), seen) }
    }

    private var copiesSeen: CopiesSeen {
        let newest = Browser.allCases.compactMap { browser in
            CopySource.newestFirst(of: browser, in: locations).first.map { (browser, $0.version) }
        }
        return CopiesSeen(newestToCopyFrom: Dictionary(uniqueKeysWithValues: newest),
                          namesInCopiesFolder: Files.names(in: locations.appCopies),
                          placesTheDockOpens: Set(dock.appTiles().compactMap(\.place)))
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

    private func summary(of profile: ProfileName, hasLauncher: Bool, _ seen: CopiesSeen) -> ProfileSummary {
        let browser = locations.browser(of: profile)
        let copy = locations.appCopy(of: profile, browser: browser)
        let hasCopy = Files.isFolderNotLink(copy)
        let parts: [ProfilePart?] = [
            hasLauncher ? nil : .launcher,
            hasCopy ? nil : .appCopy,
            Files.isFolderNotLink(locations.data(of: profile)) ? nil : .dataFolder,
        ]
        let missing = parts.compactMap { $0 }
        let version = Version.ofApp(at: copy)
        let icon = Files.isFileNotLink(locations.icon(of: profile)) ? locations.icon(of: profile) : nil
        let state = missing.isEmpty ? copyState(of: profile, browser, on: version, seen) : .current
        return ProfileSummary(name: profile, browser: browser, appVersion: version?.description,
                              isRunning: hasCopy && apps.isRunning(copy), missingParts: missing,
                              colour: IconColour.stored(in: locations.colour(of: profile)),
                              label: IconLabel.stored(in: locations.label(of: profile)),
                              icon: icon,
                              hasLogo: Files.isFileNotLink(locations.logo(of: profile)),
                              iconChanged: icon.flatMap(Files.lastChange),
                              copyState: state,
                              iconIsLost: icon != nil && hasCopy && state != .beingReplaced && !icons.hasIcon(copy),
                              dockOpensTheCopy: hasCopy && seen.placesTheDockOpens.contains(copy.resolvingSymlinksInPath().path),
                              runsWithoutItsLauncher: hasCopy && apps.hasOtherProcesses(startedFrom: copy))
    }

    private func copyState(of profile: ProfileName, _ browser: Browser, on version: Version?,
                           _ seen: CopiesSeen) -> CopyState {
        if isBeingReplaced(profile, seen) { return .beingReplaced }
        guard let newest = seen.newestToCopyFrom[browser], Version.isNewer(newest, than: version) else { return .current }
        return .updateReady(version: newest.description)
    }

    private func isBeingReplaced(_ profile: ProfileName, _ seen: CopiesSeen) -> Bool {
        seen.namesInCopiesFolder
            .compactMap { locations.makerOfIncomingCopy($0, of: profile) }
            .contains(where: apps.isAlive)
    }
}
