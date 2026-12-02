import AppKit
import ApplicationServices

struct Failure: Error {
    let reason: String
}

enum Pane: String, CaseIterable {
    case profiles = "Profiles"
    case links = "Links"
    case updates = "Updates"
    case advanced = "Advanced"
}

final class Walkthrough {
    var app: NSRunningApplication?
    var startedTheApp = false
    var failures = 0
    var layoutProblems: [String] = []
    var layoutChecks = 0
    var routerFilesBefore: [URL: Data?] = [:]
    var routerWasRunning = false
    var dailyCheckWasLoaded = false

    var process: pid_t { app?.processIdentifier ?? 0 }
    var root: Element { Element(ref: AXUIElementCreateApplication(process)) }

    var windows: [Element] {
        (root.attribute(kAXWindowsAttribute) as? [AXUIElement] ?? []).map(Element.init)
    }

    var window: Element? {
        windows.first { $0.subrole == kAXStandardWindowSubrole }
    }

    var sheet: Element? { window?.children.first { $0.role == kAXSheetRole } }
    var scope: Element? { sheet ?? window }

    var sidebar: Element? {
        window?.descendants.first { $0.role == kAXOutlineRole && $0.texts().contains(Pane.profiles.rawValue) }
    }

    var visibleText: String {
        String((scope?.texts() ?? []).joined(separator: " | ").prefix(400))
    }

    func button(_ name: String) -> Element? {
        scope?.first(kAXButtonRole, named: name)
    }

    func need<T>(_ what: String, seconds: TimeInterval = 10, _ find: () -> T?) throws -> T {
        var found: T?
        let isFound = waitUntil(seconds) {
            found = find()
            return found != nil
        }
        guard isFound, let found else {
            throw Failure(reason: "could not find \(what). Visible text: \(visibleText)")
        }
        return found
    }

    func waitFor(_ what: String, seconds: TimeInterval = 10, _ condition: () -> Bool) throws {
        guard waitUntil(seconds, condition) else {
            throw Failure(reason: "timed out waiting for \(what). Visible text: \(visibleText)")
        }
    }

    func require(_ condition: Bool, _ reason: String) throws {
        if !condition { throw Failure(reason: reason) }
    }

    func press(_ name: String) throws {
        let element = try need("the button \(name)") { button(name) }
        try require(element.press(), "the button \(name) did not accept a press")
    }

    func enterText(_ text: String, in field: Element) {
        field.focus()
        Keyboard.press(Keyboard.selectAll, holding: .maskCommand, to: process)
        Keyboard.type(text, to: process)
    }

    func show(_ pane: Pane) throws {
        try waitFor("the \(pane.rawValue) pane") {
            if window?.title == pane.rawValue { return true }
            sidebar?.all(kAXRowRole).first { $0.texts().contains(pane.rawValue) }?.select()
            return false
        }
    }

    func selectProfileRow(of profile: String = Place.profile) throws {
        let row = try need("the row of \(profile)") {
            window?.all(kAXRowRole).first { $0.texts().contains { $0.contains(profile) } }
        }
        row.select()
    }

    func openRemoval(of profile: String = Place.profile) throws {
        try show(.profiles)
        try selectProfileRow(of: profile)
        try press("Remove…")
        _ = try need("the removal sheet") { sheet }
        _ = try need("the list of what goes", seconds: 30) { button("Remove") ?? button("Remove and Delete Data") }
    }

    func closeSheetAfterRemoval() throws {
        try press("Close")
        try waitFor("the sheet to close") { sheet == nil }
    }

    func addProfile(named name: String) throws -> Element {
        try show(.profiles)
        try press("New Profile…")
        let field = try need("the name field") { sheet?.all(kAXTextFieldRole).first }
        enterText(name, in: field)
        return field
    }

    func waitForProfileFolder() throws {
        try waitFor("the data folder", seconds: 90) { Place.exists(Place.data) }
    }

    func layoutIsFine() -> String? {
        guard let window = window?.frame, let sidebar = sidebar?.frame else { return "the sidebar is not in the window" }
        let screen = CGDisplayBounds(CGMainDisplayID())
        if window.width < 700 || window.height < 500 { return "the window is too small: \(window)" }
        if sidebar.width < 100 || sidebar.height < 100 { return "the sidebar is too small: \(sidebar)" }
        if !window.insetBy(dx: -2, dy: -2).contains(sidebar) { return "the sidebar is outside the window: \(sidebar) in \(window)" }
        if !screen.intersects(sidebar) { return "the sidebar is off the screen: \(sidebar)" }
        return nil
    }

    func step(_ name: String, _ work: () throws -> String) {
        do {
            report(passed: true, name, try work())
        } catch let failure as Failure {
            report(passed: false, name, failure.reason)
        } catch {
            report(passed: false, name, "\(error)")
        }
        closeLeftOverSheet()
        layoutChecks += 1
        if let problem = layoutIsFine() { layoutProblems.append("after \(name): \(problem)") }
    }

    func closeLeftOverSheet() {
        guard sheet != nil else { return }
        (button("Close") ?? button("Cancel"))?.press()
        _ = waitUntil(5) { sheet == nil }
    }

    func report(passed: Bool, _ name: String, _ reason: String) {
        if !passed { failures += 1 }
        let verdict = passed ? "PASS" : "FAIL"
        print("\(verdict) \(name): \(reason)")
    }
}
