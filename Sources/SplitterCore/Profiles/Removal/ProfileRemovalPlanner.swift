import Foundation

struct ProfileRemovalPlanner {
    let locations: Locations
    let apps: Apps

    func plan(for profile: ProfileName, deletingData: Bool) throws -> RemovalPlan {
        try OwnFolders(locations: locations).require()
        let browser = locations.browser(of: profile)
        let found = (launchers(of: profile) + parts(of: profile, browser) + retiredCopies(of: profile)).filter(\.isFound)
        let foundData = [RemovableItem(profile.text, in: locations.profileData, .folder)].filter(\.isFound)
        let safeData = foundData.filter(\.isOwnAndNoLink)
        let leftAlone = otherAppsNamedLike(profile, browser) + (found + foundData).filter { !$0.isOwnAndNoLink }.map(\.leftAlone)
        let toRemove = found.filter(\.isOwnAndNoLink) + (deletingData ? safeData : [])
        guard !toRemove.isEmpty || !safeData.isEmpty || !leftAlone.isEmpty else {
            throw Problem("no profile named \"\(profile.text)\" was found.")
        }
        let data = safeData.map { ProfileDataFolder(profile: profile, folder: $0.place, bytes: FolderSize.bytes(in: $0.place)) }
        return RemovalPlan(subject: .profile(profile, browser), profileData: data, deletesData: deletingData && !data.isEmpty,
                           keptSettings: [], deletedForGood: [], leftAlone: leftAlone, reasonsThatStopIt: reasonsThatStopRemoval(of: profile),
                           needsWordThatAnotherBrowserIsTheDefault: false, items: toRemove)
    }

    func reasonsThatStopRemoval(of profile: ProfileName) -> [StopReason] {
        let browser = locations.browser(of: profile)
        return apps.isRunning(locations.appCopy(of: profile, browser: browser)) ? [.profileIsRunning(profile, browser)] : []
    }

    private func launchers(of profile: ProfileName) -> [RemovableItem] {
        InstalledLaunchers(locations: locations).launchers(of: profile)
            .map { RemovableItem($0.app.lastPathComponent, in: locations.launchers, .folder) }
    }

    private func otherAppsNamedLike(_ profile: ProfileName, _ browser: Browser) -> [LeftAloneItem] {
        InstalledLaunchers(locations: locations).strangersNamedLikeLaunchers
            .filter { $0.lastPathComponent == browser.appFileName(of: profile) }
            .map { LeftAloneItem(place: $0, reason: "not a launcher made by the installer") }
    }

    private func parts(of profile: ProfileName, _ browser: Browser) -> [RemovableItem] {
        [
            RemovableItem(browser.appFileName(of: profile), in: locations.appCopies, .folder),
            RemovableItem(profile.text + ".png", in: locations.icons, .file),
            RemovableItem(profile.text + ".colour", in: locations.icons, .file),
            RemovableItem(profile.text + ".label", in: locations.icons, .file),
            RemovableItem(profile.text + ".png", in: locations.logos, .file),
            RemovableItem("restart-" + profile.text, in: locations.notices, .file),
            RemovableItem("copy-" + profile.text, in: locations.notices, .file),
        ]
    }

    private func retiredCopies(of profile: ProfileName) -> [RemovableItem] {
        let starts = Browser.allCases.map { $0.title(of: profile) + " " }
        let stamped = Files.names(in: locations.retiredCopies).filter { name in
            starts.contains { start in
                name.hasPrefix(start) && name.dropFirst(start.count).wholeMatch(of: #/[0-9]{8}-[0-9]{6}\.app/#) != nil
            }
        }
        return stamped.map { RemovableItem($0, in: locations.retiredCopies, .folder) }
    }
}
