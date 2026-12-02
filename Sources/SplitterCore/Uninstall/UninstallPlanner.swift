import Foundation

struct UninstallPlanner {
    static let trashedFolders = ["apps.noindex", "master.noindex", "icons", "logos", "previous.noindex", "update.lock"]
    static let trashedFiles = ["icon-tool", "launcher.log", "update.log", "update.log.1"]
    static let namesMacOSAdds = [".DS_Store"]

    let mac: Mac

    private var locations: Locations { mac.locations }
    private var launchers: InstalledLaunchers { InstalledLaunchers(locations: locations) }
    private var routerFolder: RemovableItem { RemovableItem("router", in: locations.base, .folder) }

    func plan(deletingData: Bool) throws -> RemovalPlan {
        try mac.ownFolders.require()
        let found = partsForTheTrash(withTheLinkSettings: deletingData).filter(\.isFound)
        let data = dataFolders(measured: deletingData)
        let dataItems = data.map { RemovableItem($0.profile.text, in: locations.profileData, .folder) }
        let routerIsPresent = Files.existsEvenAsLink(locations.routerApp)
        let keptSettings = deletingData ? [] : [locations.router].filter(Files.existsEvenAsLink)
        return RemovalPlan(subject: .everything, profileData: data, deletesData: deletingData && !data.isEmpty,
                           keptSettings: keptSettings,
                           deletedForGood: partsDeletedForGood(withTheLinkSettings: deletingData),
                           leftAlone: strangers + found.filter { !$0.isOwnAndNoLink }.map(\.leftAlone),
                           reasonsThatStopIt: reasonsThatStopIt(),
                           needsWordThatAnotherBrowserIsTheDefault: routerIsPresent && mac.defaultBrowser.state == .unknown,
                           items: found.filter(\.isOwnAndNoLink) + (deletingData ? dataItems : []))
    }

    func reasonsThatStopIt() -> [StopReason] {
        runningProfiles + [updateRuns, routerIsDefaultBrowser].compactMap { $0 }
    }

    var routerFolderLink: URL? {
        Files.isLink(routerFolder.place) ? routerFolder.place : nil
    }

    private func partsDeletedForGood(withTheLinkSettings removesSettings: Bool) -> [URL] {
        let router = [locations.routerApp].filter(Files.existsEvenAsLink)
        let link = removesSettings ? [routerFolderLink].compactMap { $0 } : []
        return DailyJob(mac: mac).piecesPresent + router + link
    }

    private func partsForTheTrash(withTheLinkSettings removesSettings: Bool) -> [RemovableItem] {
        let settings = removesSettings && routerFolderLink == nil ? [routerFolder] : []
        let launcherApps = launchers.launchers.map { RemovableItem($0.app.lastPathComponent, in: locations.launchers, .folder) }
        let folders = UninstallPlanner.trashedFolders.map { RemovableItem($0, in: locations.base, .folder) }
        let files = UninstallPlanner.trashedFiles.map { RemovableItem($0, in: locations.base, .file) }
        return settings + launcherApps + folders + files
    }

    private var strangers: [LeftAloneItem] {
        let inLaunchers = launchers.strangersNamedLikeLaunchers
            .map { LeftAloneItem(place: $0, reason: "not a launcher made by the installer") }
        return inLaunchers + strangersInData + strangersInBase
    }

    private var hasOwnDataFolder: Bool { Files.isOwnFolderNotLink(locations.profileData) }

    private func isProfileData(_ name: String) -> Bool {
        ProfileName(name) != nil && RemovableItem(name, in: locations.profileData, .folder).isOwnAndNoLink
    }

    private func dataFolders(measured: Bool) -> [ProfileDataFolder] {
        guard hasOwnDataFolder else { return [] }
        let profiles = Files.names(in: locations.profileData).filter(isProfileData).compactMap { ProfileName($0) }
        return profiles.map { dataFolder(of: $0, measured: measured) }
    }

    private func dataFolder(of profile: ProfileName, measured: Bool) -> ProfileDataFolder {
        let folder = locations.data(of: profile)
        return ProfileDataFolder(profile: profile, folder: folder, bytes: measured ? FolderSize.bytes(in: folder) : nil)
    }

    private var strangersInData: [LeftAloneItem] {
        guard hasOwnDataFolder else {
            return [locations.profileData].filter(Files.existsEvenAsLink)
                .map { LeftAloneItem(place: $0, reason: "a link, not yours, or not a plain folder") }
        }
        return Files.names(in: locations.profileData)
            .filter { !isProfileData($0) && !UninstallPlanner.namesMacOSAdds.contains($0) }
            .map { LeftAloneItem(place: locations.profileData.appendingPathComponent($0),
                                 reason: "not a profile data folder made by the installer") }
    }

    private var strangersInBase: [LeftAloneItem] {
        let ours = DailyJob(mac: mac).pieces.map(\.lastPathComponent) + ["router", "data"]
        let known = UninstallPlanner.trashedFolders + UninstallPlanner.trashedFiles + ours + UninstallPlanner.namesMacOSAdds
        guard Files.isOwnFolderNotLink(locations.base) else { return [] }
        return Files.names(in: locations.base).filter { !known.contains($0) }
            .map { LeftAloneItem(place: locations.base.appendingPathComponent($0), reason: "not made by this tool") }
    }

    private var runningProfiles: [StopReason] {
        Browser.allCases.flatMap { browser in
            Files.names(in: locations.appCopies).compactMap(browser.profile(namedBy:))
                .filter { mac.apps.isRunning(locations.appCopy(of: $0, browser: browser)) }
                .map { StopReason.profileIsRunning($0, browser) }
        }
    }

    private var updateRuns: StopReason? {
        guard Files.isFileNotLink(locations.updateRunLock) else { return nil }
        do {
            guard let lock = try UpdaterRunLock.take(at: locations.updateRunLock) else { return .updateIsRunning }
            lock.release()
            return nil
        } catch {
            return nil
        }
    }

    private var routerIsDefaultBrowser: StopReason? {
        let routerIsPresent = Files.existsEvenAsLink(locations.routerApp)
        return routerIsPresent && mac.defaultBrowser.state == .router ? .routerIsDefaultBrowser : nil
    }
}
