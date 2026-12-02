import AppKit
import ApplicationServices

enum ChromePlace {
    static let profile = "Walkthrough Chrome"
    static let installedChrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
    static let launcher = Place.home.appendingPathComponent("Applications/Chrome \(profile).app")
    static let appCopy = Place.base.appendingPathComponent("apps.noindex/Chrome \(profile).app")
    static let data = Place.base.appendingPathComponent("data/\(profile)")
    static let leftovers = ["icons/\(profile).png", "icons/\(profile).colour", "icons/\(profile).label",
                            "logos/\(profile).png"].map { Place.base.appendingPathComponent($0) }
    static let updaterPrefs = Place.home.appendingPathComponent("Library/Application Support/Google/GoogleUpdater/prefs.json")
    static let secondsForTheUpdaterToSaveItsPrefs: TimeInterval = 45

    static func appGooglesUpdaterUpdates() -> String? {
        guard let bytes = Place.bytes(of: updaterPrefs),
              let prefs = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let data = prefs["updateclientdata"] as? [String: Any],
              let apps = data["apps"] as? [String: Any],
              let chrome = apps["com.google.chrome"] as? [String: Any] else { return nil }
        return chrome["ecp"] as? String
    }
}

extension Walkthrough {
    func chromeProfileIsAddedOpenedAndRemoved() throws -> String {
        guard Place.exists(ChromePlace.installedChrome) else {
            return "Google Chrome is not in /Applications, so there is nothing to check"
        }
        try require(!Place.exists(ChromePlace.launcher) && !Place.exists(ChromePlace.data),
                    "\(ChromePlace.profile) already exists on this Mac")
        _ = try addProfile(named: ChromePlace.profile)
        let choice = try need("the browser choice Chrome") { sheet?.first(kAXRadioButtonRole, named: "Chrome") }
        try require(choice.press(), "the browser choice Chrome did not accept a press")
        try waitFor("Add Profile to be enabled") { button("Add Profile")?.isEnabled == true }
        try press("Add Profile")
        try waitFor("the sheet to close", seconds: 600) { sheet == nil }
        let copy = try need("the running Chrome copy", seconds: 60) { Machine.running(at: ChromePlace.appCopy) }
        let arguments = Machine.run("/bin/ps", ["-o", "args=", "-p", "\(copy.processIdentifier)"])
        try require(arguments.contains("--disable-updater-scheduler"), "the copy started without --disable-updater-scheduler")
        try require(arguments.contains("--no-first-run"), "the copy started without --no-first-run")
        pause(ChromePlace.secondsForTheUpdaterToSaveItsPrefs)
        let updated = ChromePlace.appGooglesUpdaterUpdates()
        try require(updated == ChromePlace.installedChrome.path, "Google's updater now updates \(updated ?? "nothing")")
        Machine.quitProfileBraveCopies()
        try openRemoval(of: ChromePlace.profile)
        try waitFor("the Remove button to be enabled", seconds: 30) { button("Remove")?.isEnabled == true }
        try press("Remove")
        _ = try need("the Close button", seconds: 60) { button("Close") }
        try require(!Place.exists(ChromePlace.launcher) && !Place.exists(ChromePlace.appCopy), "launcher or app copy is still there")
        try closeSheetAfterRemoval()
        return "Chrome was chosen, the copy ran with --disable-updater-scheduler and --no-first-run, Google's updater still updates "
            + "\(ChromePlace.installedChrome.path), and Remove took launcher and app copy"
    }
}
