import Foundation

struct RemovalPlanner {
    let locations: Locations
    let apps: Apps

    func plan(for profile: ProfileName, deletingData: Bool) throws -> RemovalPlan {
        try requireFoldersThatAreOwnAndNoLinks()
        let data = RemovableItem(profile.text, in: locations.profileData, .folder)
        let found = (launchers(of: profile) + parts(of: profile) + retiredCopies(of: profile))
            .filter { $0.isPresent && $0.isSpelledAsOnDisk }
        let foundData = [data].filter { $0.isPresent && $0.isSpelledAsOnDisk }
        let safeData = foundData.first { $0.isOwnAndNoLink }
        let leftAlone = otherAppsNamedLike(profile) + (found + foundData).filter { !$0.isOwnAndNoLink }.map(\.leftAlone)
        let toRemove = found.filter(\.isOwnAndNoLink) + (deletingData ? foundData.filter(\.isOwnAndNoLink) : [])
        guard !toRemove.isEmpty || safeData != nil || !leftAlone.isEmpty else {
            throw Problem("no profile named \"\(profile.text)\" was found.")
        }
        return RemovalPlan(profile: profile, dataFolder: safeData?.place, deletesData: deletingData && safeData != nil,
                           dataBytes: safeData.flatMap { FolderSize.bytes(in: $0.place) }, leftAlone: leftAlone,
                           reasonsThatStopIt: reasonsThatStopRemoval(of: profile), items: toRemove)
    }

    func reasonsThatStopRemoval(of profile: ProfileName) -> [String] {
        apps.isRunning(locations.appCopy(of: profile)) ? ["Brave \(profile.text) is running. Quit it first."] : []
    }

    func requireFoldersThatAreOwnAndNoLinks() throws {
        guard Files.hasNoLinkOnItsPath(locations.home) else {
            throw Problem("the path of the home folder holds a link: \(locations.home.path)")
        }
        for folder in [locations.base, locations.launchers] where Files.existsEvenAsLink(folder) {
            guard Files.isOwnFolderNotLink(folder), Files.hasNoLinkOnItsPath(folder) else {
                throw Problem("\(folder.path) is a link or is not yours. Nothing was changed.")
            }
        }
    }

    private func appsInLaunchers() -> [RemovableItem] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: locations.launchers.path)) ?? []).sorted()
        return names.filter { $0.hasSuffix(".app") }.map { RemovableItem($0, in: locations.launchers, .folder) }
    }

    private func launchers(of profile: ProfileName) -> [RemovableItem] {
        appsInLaunchers().filter { LauncherApp(app: $0.place).profile == profile }
    }

    private func otherAppsNamedLike(_ profile: ProfileName) -> [LeftAloneItem] {
        let named = appsInLaunchers().filter { $0.place.lastPathComponent == profile.appFileName }
        return named.filter { LauncherApp(app: $0.place).profile != profile }
            .map { LeftAloneItem(place: $0.place, reason: "not a launcher made by the installer") }
    }

    private func parts(of profile: ProfileName) -> [RemovableItem] {
        [
            RemovableItem(profile.appFileName, in: locations.appCopies, .folder),
            RemovableItem(profile.text + ".png", in: locations.icons, .file),
            RemovableItem(profile.text + ".colour", in: locations.icons, .file),
            RemovableItem(profile.text + ".png", in: locations.logos, .file),
            RemovableItem("restart-" + profile.text, in: locations.notices, .file),
            RemovableItem("copy-" + profile.text, in: locations.notices, .file),
        ]
    }

    private func retiredCopies(of profile: ProfileName) -> [RemovableItem] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: locations.retiredCopies.path)) ?? []).sorted()
        let start = Brave.profileAppNameStart + profile.text + " "
        let stamped = names.filter { name in
            name.hasPrefix(start) && name.dropFirst(start.count).wholeMatch(of: #/[0-9]{8}-[0-9]{6}\.app/#) != nil
        }
        return stamped.map { RemovableItem($0, in: locations.retiredCopies, .folder) }
    }
}
