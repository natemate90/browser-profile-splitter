import Foundation

struct UninstallPlanner {
    static let trashedFolders = ["apps.noindex", "master.noindex", "icons", "logos", "previous.noindex", "update.lock"]
    static let trashedFiles = ["icon-tool", "launcher.log", "update.log", "update.log.1"]
    static let removedWithTheUpdateJobOrRouter = [
        "router", "notices", "tmp.noindex", "bin", "brave-profile-update.sh", "update-status", "update-agent.err",
        "update-run.lock", "update-busy-since", "update-reopen-message",
    ]
    static let namesMacOSAdds = [".DS_Store"]

    let locations: Locations
    let apps: Apps
    let routerProcesses: RouterProcesses
    let defaultBrowser: DefaultBrowser

    func plan(deletingData: Bool) throws -> UninstallPlan {
        try OwnFolders(locations: locations).require()
        let routerFolder = RemovableItem("router", in: locations.base, .folder)
        let found = ([routerFolder].filter { !isLink($0.place) } + launchers + partsInBase).filter(isFound)
        let data = dataFolders(measured: deletingData)
        let dataItems = data.map { RemovableItem($0.profile.text, in: locations.profileData, .folder) }
        let leftAlone = strangersInLaunchers + found.filter { !$0.isOwnAndNoLink }.map(\.leftAlone)
            + strangersInData + strangersInBase
        return UninstallPlan(agentFile: present(locations.updateAgent), routerApp: present(locations.routerApp),
                             routerFolderLink: isLink(routerFolder.place) ? routerFolder.place : nil,
                             profileData: data, deletesData: deletingData && !data.isEmpty, leftAlone: leftAlone,
                             reasonsThatStopIt: reasonsThatStopIt(), defaultBrowser: defaultBrowser.state,
                             items: found.filter(\.isOwnAndNoLink) + (deletingData ? dataItems : []))
    }

    func reasonsThatStopIt() -> [String] {
        runningProfiles + [routerRuns, updateRuns, routerIsDefaultBrowser].compactMap { $0 }
    }

    private func present(_ place: URL) -> URL? {
        Files.existsEvenAsLink(place) ? place : nil
    }

    private func isLink(_ place: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: place.path)) != nil
    }

    private func isFound(_ item: RemovableItem) -> Bool {
        item.isPresent && item.isSpelledAsOnDisk
    }

    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private var appsInLaunchers: [RemovableItem] {
        names(in: locations.launchers).filter { $0.hasSuffix(".app") && $0 != RouterApp.fileName }
            .map { RemovableItem($0, in: locations.launchers, .folder) }
    }

    private var launchers: [RemovableItem] {
        appsInLaunchers.filter { LauncherApp(app: $0.place).profile != nil }
    }

    private var strangersInLaunchers: [LeftAloneItem] {
        appsInLaunchers.filter { $0.place.lastPathComponent.hasPrefix(Brave.profileAppNameStart) }
            .filter { LauncherApp(app: $0.place).profile == nil }
            .map { LeftAloneItem(place: $0.place, reason: "not a launcher made by the installer") }
    }

    private var partsInBase: [RemovableItem] {
        UninstallPlanner.trashedFolders.map { RemovableItem($0, in: locations.base, .folder) }
            + UninstallPlanner.trashedFiles.map { RemovableItem($0, in: locations.base, .file) }
    }

    private var hasOwnDataFolder: Bool { Files.isOwnFolderNotLink(locations.profileData) }

    private func isProfileData(_ name: String) -> Bool {
        ProfileName(name) != nil && RemovableItem(name, in: locations.profileData, .folder).isOwnAndNoLink
    }

    private func dataFolders(measured: Bool) -> [ProfileDataFolder] {
        guard hasOwnDataFolder else { return [] }
        let profiles = names(in: locations.profileData).filter(isProfileData).compactMap { ProfileName($0) }
        return profiles.map { dataFolder(of: $0, measured: measured) }
    }

    private func dataFolder(of profile: ProfileName, measured: Bool) -> ProfileDataFolder {
        let folder = locations.data(of: profile)
        return ProfileDataFolder(profile: profile, folder: folder, bytes: measured ? FolderSize.bytes(in: folder) : nil)
    }

    private var strangersInData: [LeftAloneItem] {
        guard hasOwnDataFolder else {
            return [present(locations.profileData)].compactMap { $0 }
                .map { LeftAloneItem(place: $0, reason: "a link, not yours, or not a plain folder") }
        }
        return names(in: locations.profileData)
            .filter { !isProfileData($0) && !UninstallPlanner.namesMacOSAdds.contains($0) }
            .map { LeftAloneItem(place: locations.profileData.appendingPathComponent($0),
                                 reason: "not a profile data folder made by the installer") }
    }

    private var strangersInBase: [LeftAloneItem] {
        let known = UninstallPlanner.trashedFolders + UninstallPlanner.trashedFiles
            + UninstallPlanner.removedWithTheUpdateJobOrRouter + UninstallPlanner.namesMacOSAdds + ["data"]
        guard Files.isOwnFolderNotLink(locations.base) else { return [] }
        return names(in: locations.base).filter { !known.contains($0) }
            .map { LeftAloneItem(place: locations.base.appendingPathComponent($0), reason: "not made by this tool") }
    }

    private var runningProfiles: [String] {
        names(in: locations.appCopies).filter { $0.hasSuffix(".app") }
            .filter { apps.isRunning(locations.appCopies.appendingPathComponent($0, isDirectory: true)) }
            .map { "\($0.dropLast(".app".count)) is running. Quit it first." }
    }

    private var routerRuns: String? {
        guard routerProcesses.isRunning(locations.routerApp) else { return nil }
        return "Brave Link Router is running. Quit it with: pkill -f \"\(RouterApp.program(in: locations.routerApp).path)\""
    }

    private var updateRuns: String? {
        guard Files.isFileNotLink(locations.updateRunLock) else { return nil }
        do {
            guard let lock = try UpdaterRunLock.take(at: locations.updateRunLock) else {
                return "An update run is in progress. Wait until it has finished."
            }
            lock.release()
            return nil
        } catch {
            return nil
        }
    }

    private var routerIsDefaultBrowser: String? {
        guard Files.existsEvenAsLink(locations.routerApp), defaultBrowser.state == .router else { return nil }
        return "Brave Link Router is still the default browser. Open System Settings, then Desktop & Dock. "
            + "Set \"Default web browser\" to another browser."
    }
}
