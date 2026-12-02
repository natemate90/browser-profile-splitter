import AppKit
import ApplicationServices

extension Walkthrough {
    func appStarts() throws -> String {
        try require(Place.exists(Place.installedApp), "the app is not installed in /Applications")
        startedTheApp = Machine.running(Place.appIdentifier) == nil
        _ = Machine.run("/usr/bin/open", [Place.installedApp.path])
        app = try need("the running app", seconds: 30) { Machine.running(Place.appIdentifier) }
        app?.activate()
        _ = try need("the app window", seconds: 30) { window }
        for pane in Pane.allCases {
            _ = try need("the sidebar row \(pane.rawValue)", seconds: 30) {
                sidebar?.all(kAXRowRole).first { $0.texts().contains(pane.rawValue) }
            }
        }
        return "the sidebar shows Profiles, Links, Updates and Advanced"
    }

    func installedPartsAreUpdated() throws -> String {
        guard waitUntil(8, { button("Finish Update") != nil }) else { return "the bar is not offered, nothing to update" }
        let sentence = try need("the sentence about the update") {
            window?.texts().first { $0.hasPrefix("Finish updating the app: ") && $0.hasSuffix(" replacing.") }
        }
        try press("Finish Update")
        try waitFor("the bar to go", seconds: 120) { button("Finish Update") == nil }
        return "\"\(sentence)\" was shown, and the bar went after Finish Update"
    }

    func profileIsCreated() throws -> String {
        try require(!Place.exists(Place.launcher) && !Place.exists(Place.data), "\(Place.profile) already exists on this Mac")
        let field = try addProfile(named: "Bad/Name")
        let problem = try need("the problem about the name") { sheet?.texts().first { $0.hasPrefix("The name may only hold") } }
        try require(button("Add Profile")?.isEnabled == false, "Add Profile is enabled for an invalid name")
        enterText(Place.profile, in: field)
        try waitFor("Add Profile to be enabled") { button("Add Profile")?.isEnabled == true }
        try press("Add Profile")
        try waitFor("the sheet to close", seconds: 180) { sheet == nil }
        try waitForProfileFolder()
        let missing = ([Place.launcher, Place.appCopy, Place.data] + Place.iconFiles).filter { !Place.exists($0) }
        try require(missing.isEmpty, "missing after adding: \(missing.map(\.lastPathComponent).joined(separator: ", "))")
        return "invalid name showed \"\(problem)\" with Add Profile off; the valid name made launcher, app copy, data folder and icon files"
    }

    func removalIsCancelledThenKeepsTheData() throws -> String {
        Machine.quitProfileBraveCopies()
        try Data("walkthrough".utf8).write(to: Place.marker)
        try openRemoval()
        try waitFor("the Remove button to be enabled", seconds: 30) { button("Remove")?.isEnabled == true }
        app?.activate()
        Keyboard.press(Keyboard.returnKey, to: process)
        try waitFor("Return to close the sheet") { sheet == nil }
        try require(Place.exists(Place.launcher) && Place.exists(Place.appCopy), "Return removed the profile")
        try openRemoval()
        try waitFor("the Remove button to be enabled", seconds: 30) { button("Remove")?.isEnabled == true }
        try press("Remove")
        _ = try need("the Close button", seconds: 60) { button("Close") }
        try require(!Place.exists(Place.launcher) && !Place.exists(Place.appCopy), "launcher or app copy is still there")
        try require(Place.exists(Place.marker), "the data folder or its marker is gone")
        try closeSheetAfterRemoval()
        return "Return cancelled and removed nothing; Remove took launcher and app copy and kept the data"
    }

    func keptDataIsUsedAgain() throws -> String {
        _ = try addProfile(named: Place.profile)
        _ = try need("the offer to use the data") { sheet?.control(kAXCheckBoxRole, "Use the data that is still there") }
        try require(button("Add Profile")?.isEnabled == false, "Add Profile is on before the data is accepted")
        _ = try need("the checkbox") { sheet?.control(kAXCheckBoxRole, "Use the data that is still there") }.press()
        try waitFor("Add Profile to be enabled") { button("Add Profile")?.isEnabled == true }
        try press("Add Profile")
        try waitFor("the sheet to close", seconds: 180) { sheet == nil }
        try waitFor("the launcher", seconds: 60) { Place.exists(Place.launcher) }
        try require(Place.exists(Place.marker), "the marker file in the data folder is gone")
        return "\"Use the data that is still there\" was offered and the marker file survived"
    }

    func dataIsDeletedAfterTheWord() throws -> String {
        Machine.quitProfileBraveCopies()
        try openRemoval()
        let toggle = try need("the delete data switch") { sheet?.control(kAXCheckBoxRole, "Also delete the profile data") }
        try require(toggle.press(), "the delete data switch did not accept a press")
        let field = try need("the word field") { sheet?.all(kAXTextFieldRole).first }
        let destructive = "Remove and Delete Data"
        _ = try need("the button \(destructive)") { button(destructive) }
        enterText("wrong", in: field)
        try require(button(destructive)?.isEnabled == false, "\(destructive) is on for a wrong word")
        enterText("delete", in: field)
        try waitFor("\(destructive) to be enabled") { button(destructive)?.isEnabled == true }
        try press(destructive)
        _ = try need("the Close button", seconds: 60) { button("Close") }
        try require(!Place.exists(Place.data), "the data folder is still there")
        try closeSheetAfterRemoval()
        return "the button stayed off for a wrong word, came on for delete, and the data folder went"
    }

    func updatesPaneWorks() throws -> String {
        try show(.updates)
        let before = lastCheck()
        let minute = Date().formatted(date: .abbreviated, time: .shortened)
        if before.hasPrefix(minute) {
            _ = waitUntil(70) { Date().formatted(date: .abbreviated, time: .shortened) != minute }
        }
        let seen = Set(window?.texts() ?? [])
        try press("Check Now")
        try waitFor("the check to end", seconds: 90) { button("Check Now")?.isEnabled == true && lastCheck() != before }
        let sentence = try need("the sentence about the check") {
            window?.texts().first { !seen.contains($0) && $0.hasSuffix(".") && $0 != lastCheck() }
        }
        let wasLoaded = Machine.dailyCheckIsLoaded()
        for wanted in [!wasLoaded, wasLoaded] {
            let toggle = try need("the daily check switch") { window?.control(kAXCheckBoxRole, "Check for a new Brave every day") }
            try require(toggle.press(), "the daily check switch did not accept a press")
            try waitFor("the daily check to be \(wanted ? "loaded" : "unloaded")", seconds: 60) {
                Machine.dailyCheckIsLoaded() == wanted
            }
            try waitFor("the switch to be free again", seconds: 60) { button("Check Now")?.isEnabled == true }
        }
        return "Check Now ended with \"\(sentence)\" and Last check changed; the daily check went \(wasLoaded ? "off and on" : "on and off") in launchctl"
    }

    func linksPaneWorks() throws -> String {
        try show(.links)
        let popup = try need("the time picker") { window?.control(kAXPopUpButtonRole, "Time to choose a profile") }
        let fileBefore = Place.contents(of: Place.switcherSeconds)
        let wanted = popup.value == "2 seconds" ? "3 seconds" : "2 seconds"
        popup.press()
        let item = try need("the menu item \(wanted)") { root.descendants.first { $0.role == kAXMenuItemRole && $0.isNamed(wanted) } }
        try require(item.press(), "the menu item did not accept a press")
        try waitFor("switcher-seconds to change") { Place.contents(of: Place.switcherSeconds) != fileBefore }
        let names = try need("the profile order list") { orderNames() }
        let orderBefore = names
        let row = try need("the first profile in the order list") { window?.all(kAXRowRole).first { $0.texts() == [orderBefore[0]] } }
        row.select()
        try waitFor("Move Down to be enabled") { button("Move Down")?.isEnabled == true }
        try press("Move Down")
        try waitFor("the order file to change") { orderFileNames() != nil && orderFileNames() != orderBefore }
        try press("Move Up")
        try waitFor("the order file to be restored") { orderFileNames() == orderBefore }
        return "the time picker rewrote switcher-seconds (\(wanted)); Move Down changed the order file and Move Up restored it"
    }

    func lastCheck() -> String {
        let texts = window?.texts() ?? []
        guard let index = texts.firstIndex(of: "Last check"), index + 1 < texts.count else { return "" }
        return texts[index + 1]
    }

    func orderNames() -> [String]? {
        let names = (window?.all(kAXRowRole) ?? []).compactMap { $0.texts().first }
            .filter { !Pane.allCases.map(\.rawValue).contains($0) && !$0.contains("seconds") }
        return names.count > 1 ? names : nil
    }

    func orderFileNames() -> [String]? {
        Place.contents(of: Place.order).map { $0.split(separator: "\n").map(String.init) }
    }

    func leaveTheMachineAsFound() throws -> String {
        Machine.quitProfileBraveCopies()
        Machine.removeWhatTheTestMade()
        if !routerWasRunning { Machine.quitRouter() }
        let lost = routerFilesBefore.filter { file, bytes in (try? Place.putBack(bytes, to: file)) == nil }.keys
        try require(lost.isEmpty, "not put back: \(lost.map(\.lastPathComponent).joined(separator: ", "))")
        let leftovers = [Place.launcher, Place.appCopy, Place.data, Place.csvFolder, ChromePlace.launcher,
                         ChromePlace.appCopy, ChromePlace.data].filter(Place.exists)
        try require(leftovers.isEmpty, "still there: \(leftovers.map(\.lastPathComponent).joined(separator: ", "))")
        try require(Machine.dailyCheckIsLoaded() == dailyCheckWasLoaded, "the daily check is not in its original state")
        try require(Machine.profileBraveCopies().isEmpty, "a Brave copy of the test profile is still running")
        return "test profile and data gone, settings files restored, daily check as before"
    }
}
