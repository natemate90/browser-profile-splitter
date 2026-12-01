import AppKit
import ApplicationServices

extension Walkthrough {
    func rulesAreChangedInTheList() throws -> String {
        Machine.quitProfileBraveCopies()
        try showRules()
        let before = TestRule.stored()
        let other = try need("a second profile for a rule") { otherRuleProfile() }
        try addRule(for: TestRule.typedSite)
        try waitForRules(before + [TestRule.line(TestRule.typedSite, Place.profile)], "adding a rule")
        try addRule(for: TestRule.secondSite)
        try toggle(other, inRuleFor: TestRule.secondSite)
        let second = TestRule.line(TestRule.secondSite, Place.profile, other)
        try waitForRules(before + [TestRule.line(TestRule.typedSite, Place.profile), second], "adding a second profile")

        try clickSite(TestRule.typedSite)
        Keyboard.press(Keyboard.selectAll, holding: .maskCommand, to: process)
        Keyboard.type(TestRule.site, to: process)
        try waitFor("the typed site") { siteField(TestRule.site) != nil }
        Keyboard.press(Keyboard.returnKey, to: process)
        let first = TestRule.line(TestRule.site, Place.profile)
        try waitForRules(before + [first, second], "typing right after a click in a site")

        try dragRule(TestRule.secondSite, above: TestRule.site)
        try waitForRules(before + [second, first], "dragging a rule up")
        try removeRule(TestRule.secondSite)
        try waitForRules(before + [first], "removing a rule")
        try waitFor("the removed rule to leave the list") { siteField(TestRule.secondSite) == nil }
        pause(1)
        Keyboard.press(Keyboard.undo, holding: .maskCommand, to: process)
        try waitForRules(before + [second, first], "Undo")
        return "rules were added, changed right after one click, dragged and removed, and Undo put one back"
    }

    func rulesAreExportedAndImported() throws -> String {
        try showRules()
        let all = TestRule.stored()
        let first = TestRule.line(TestRule.site, Place.profile)
        try require(all.last == first, "the test rule is not the last one")
        try FileManager.default.createDirectory(at: Place.csvFolder, withIntermediateDirectories: false)
        try choose(Place.csvFolder, after: "Export…", nameStart: Place.exportedName)
        try waitFor("the exported file") { Place.exists(Place.exportedRules) }

        try removeRule(TestRule.site)
        try waitForRules(all.dropLast(), "removing the exported rule")
        try choose(Place.exportedRules, after: "Import…")
        try waitForRules(all, "importing the exported file")

        let badRows = "good.walkthrough.example,\(Place.profile)\nbad.walkthrough.example\n"
        try Data(badRows.utf8).write(to: Place.badRules)
        try choose(Place.badRules, after: "Import…")
        _ = try need("the message about row 2") { window?.texts().first { $0.hasPrefix("Row 2 has a problem") } }
        try require(TestRule.stored() == all, "a file with a bad row changed the rules")
        return "an exported rule came back through import, and a file with a bad row changed nothing"
    }

    func linkFollowsItsRule() throws -> String {
        let link = "http://\(TestRule.site)"
        try require(Place.exists(Place.routerApp), "the link router is not installed")
        try require(TestRule.stored().last == TestRule.line(TestRule.site, Place.profile), "the test rule is not stored")
        Machine.quitProfileBraveCopies()
        let clickBefore = Place.contents(of: Place.lastClick)
        _ = Machine.run("/usr/bin/open", ["-a", Place.routerApp.path, link + "/page"])
        let wanted = ["link=\(link) ", "copy=\"Brave \(Place.profile)\"", "outcome=started ", "rule=site"]
        try waitFor("the link to reach the test profile", seconds: 60) {
            guard let click = Place.contents(of: Place.lastClick), click != clickBefore else { return false }
            return wanted.allSatisfy(click.contains)
        }
        try showRules()
        let others = TestRule.stored().filter { !$0.contains(TestRule.domain) }
        try removeRule(TestRule.secondSite)
        try removeRule(TestRule.site)
        try waitForRules(others, "removing the test rules")
        return "a link started the one profile of its rule, and the test rules were removed again"
    }

    private func showRules() throws {
        app?.activate()
        try show(.links)
        try waitFor("the app to be in front") { isInFront }
        let frame = try need("the frame of the window") { window?.frame }
        ScreenInput.scrollDown(at: CGPoint(x: frame.maxX - 12, y: frame.midY))
    }

    private var isInFront: Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == process
    }

    private func otherRuleProfile() -> String? {
        let ending = ", new rule"
        return window?.all(kAXCheckBoxRole).map(\.summary)
            .filter { $0.hasSuffix(ending) }
            .map { String($0.dropLast(ending.count)) }
            .first { $0 != Place.profile }
    }

    private func addRule(for site: String) throws {
        try showRules()
        try clickSite("")
        Keyboard.type(site, to: process)
        try waitFor("the typed site") { siteField(site) != nil }
        try toggle(Place.profile, inRuleFor: site)
    }

    private func clickSite(_ site: String) throws {
        ScreenInput.click(try middle(of: need("the site field \"\(site)\"") { siteField(site) }))
    }

    private func siteField(_ site: String) -> Element? {
        window?.all(kAXTextFieldRole).last { $0.value == site }
    }

    private func toggle(_ profile: String, inRuleFor site: String) throws {
        let name = "\(profile), \(site)"
        let box = try need("the profile button \(name)") { window?.first(kAXCheckBoxRole, named: name) }
        try require(box.press(), "the profile button \(name) did not accept a press")
    }

    private func removeRule(_ site: String) throws {
        try press("Remove \(site)")
    }

    private func dragRule(_ site: String, above other: String) throws {
        try showRules()
        let end = try middle(of: handle(of: other))
        ScreenInput.drag(from: try middle(of: handle(of: site)), to: CGPoint(x: end.x + 4, y: end.y - 20))
    }

    private func handle(of site: String) throws -> Element {
        try need("the handle of \(site)") { window?.first(kAXImageRole, named: "Place in the list, \(site)") }
    }

    private func middle(of element: Element) throws -> CGPoint {
        guard isInFront, let frame = element.frame, let window = window?.frame, window.contains(frame) else {
            throw Failure(reason: "a place to click is not on screen in the app")
        }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func waitForRules(_ lines: [String], _ change: String) throws {
        guard !waitUntil(10, { TestRule.stored() == lines }) else { return }
        let stored = TestRule.stored().filter { $0.contains(TestRule.domain) }
        let fields = (window?.all(kAXTextFieldRole) ?? []).map(\.value)
        throw Failure(reason: "the rules file is not as expected after \(change). Test rules: \(stored). "
            + "Sites in the list: \(fields). The cursor is in: \(focused?.role ?? "nothing") "
            + "\"\(focused?.value ?? "")\"")
    }

    private var focused: Element? {
        root.attribute(kAXFocusedUIElementAttribute).map { Element(ref: $0 as! AXUIElement) }
    }

    private func choose(_ place: URL, after name: String, nameStart: String? = nil) throws {
        try showRules()
        ScreenInput.click(try middle(of: need("the button \(name)") { button(name) }))
        do {
            try waitFor("the file panel") { isInFront && !panelElements(kAXButtonRole, "Cancel").isEmpty }
            ScreenInput.press(ScreenInput.goToFolder, holding: [.command, .shift])
            pause(1.5)
            ScreenInput.press(Keyboard.selectAll, holding: [.command])
            ScreenInput.type(place.path)
            pause(1.5)
            ScreenInput.press(Keyboard.returnKey)
            try waitFor("the panel to show \(Place.csvFolder.lastPathComponent)") { panelShowsTheFolder(nameStart) }
            try require(isInFront, "the app is no longer in front")
            ScreenInput.press(Keyboard.returnKey)
            try waitFor("the file panel to close") { panelElements(kAXButtonRole, "Cancel").isEmpty }
        } catch {
            panelElements(kAXButtonRole, "Cancel").last?.press()
            throw error
        }
    }

    private func panelShowsTheFolder(_ nameStart: String?) -> Bool {
        let folder = Place.csvFolder.lastPathComponent
        guard panelElements(kAXPopUpButtonRole).contains(where: { $0.value == folder }) else { return false }
        guard let nameStart else { return true }
        return panelElements(kAXTextFieldRole).contains { $0.value.hasPrefix(nameStart) }
    }

    private func panelElements(_ role: String, _ name: String? = nil) -> [Element] {
        windows.flatMap { $0.all(role) }.filter { name == nil || $0.isNamed(name!) }
    }
}
