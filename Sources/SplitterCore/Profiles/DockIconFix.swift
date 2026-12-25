import Foundation

struct DockIconFix {
    let locations: Locations
    let dock: Dock
    let log: LogFile

    func pointAtLauncher(_ profile: ProfileName) throws {
        let browser = locations.browser(of: profile)
        let copy = locations.appCopy(of: profile, browser: browser)
        let launcher = locations.launcher(of: profile, browser: browser)
        guard Files.isFolderNotLink(copy) else {
            throw Problem("no \(browser.name) copy for \"\(profile.text)\". Add the profile first.")
        }
        guard Files.isFolderNotLink(launcher) else {
            throw Problem("the launcher of \"\(profile.text)\" is missing. Add the profile again.")
        }
        let tiles = dock.appTiles()
        guard let old = tiles.first(where: { $0.opens(copy) }) else {
            throw Problem("no Dock icon opens the app copy of \"\(profile.text)\".")
        }
        let new = DockTile(opening: launcher)
        var launcherHasItsTile = tiles.contains { $0.opens(launcher) }
        log.record(launcherHasItsTile
            ? "Removing the Dock icon that opens \(old.address ?? ""). The Dock already has \(new.address ?? "")."
            : "Changing the Dock icon that opens \(old.address ?? "") into one that opens \(new.address ?? "").")
        let fixed = tiles.compactMap { tile -> DockTile? in
            guard tile.opens(copy) else { return tile }
            defer { launcherHasItsTile = true }
            return launcherHasItsTile ? nil : new
        }
        try dock.replaceAppTiles(with: fixed)
    }
}
