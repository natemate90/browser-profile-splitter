import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct RouterSetupTests {
    let scene: ProfileScene

    init() throws {
        scene = try ProfileScene()
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }
    private var mac: FakeLaunchdAndRouter { scene.system }
    private var router: RouterSetup { RouterSetup(mac: scene.mac) }
    private var app: URL { locations.routerApp }
    private var program: URL { app.appendingPathComponent("Contents/MacOS/brave-link-router") }
    private var otherBrowser: URL { scene.root.appendingPathComponent("browsers/Other Browser.app", isDirectory: true) }

    private func turnOn() throws -> RouterTurnedOn {
        try router.turnOn(installing: scene.builtLinkRouter)
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func setDefaultBrowser(_ browser: URL?) throws {
        try scene.makeApp(at: otherBrowser, identifier: "com.example.browser")
        mac.appsOpeningWebLinks = ["http": browser, "https": browser].compactMapValues { $0 }
    }

    @Test func buildsTheAppAroundTheBuiltProgramUnderTheSameNameAndIdentifier() throws {
        defer { scene.remove() }
        let done = try turnOn()
        #expect(done.app == app && app.path.hasSuffix("/Applications/Brave Link Router.app"))
        #expect(scene.text(of: program) == "the link router program")
        #expect(InfoPlist.text("CFBundleIdentifier", ofApp: app) == "local.brave-profiles.link-router")
        #expect(scene.permissions(of: program) == 0o755 && scene.permissions(of: app) == 0o755)
        #expect(scene.permissions(of: InfoPlist.file(ofApp: app)) == 0o644)
        #expect(done.settingsFolder == locations.router && scene.permissions(of: locations.router) == 0o700)
        #expect(done.lastClick == locations.router.appendingPathComponent("last-click") && done.isRegistered)
        #expect(scene.names(in: locations.updateWork).isEmpty)
    }

    @Test func theInfoPlistHoldsExactlyWhatTheBashInstallerShipped() throws {
        defer { scene.remove() }
        _ = try turnOn()
        let built = try Data(contentsOf: InfoPlist.file(ofApp: app))
        let new = try #require(try PropertyListSerialization.propertyList(from: built, format: nil) as? NSDictionary)
        let pages: (String, String) -> NSDictionary = { name, type in
            ["CFBundleTypeName": name, "CFBundleTypeRole": "Viewer", "LSTypeIsPackage": 0, "LSItemContentTypes": [type]]
        }
        let shipped: NSDictionary = [
            "CFBundleDevelopmentRegion": "en",
            "CFBundleDisplayName": "Brave Link Router",
            "CFBundleExecutable": "brave-link-router",
            "CFBundleIdentifier": "local.brave-profiles.link-router",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": "Brave Link Router",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSMinimumSystemVersion": "14.0",
            "LSUIElement": true,
            "NSAppleEventsUsageDescription": "Brave Link Router hands a clicked link to the Brave window you used last.",
            "CFBundleURLTypes": [["CFBundleTypeRole": "Viewer", "CFBundleURLName": "Web site URL",
                                  "CFBundleURLSchemes": ["http", "https"]]],
            "CFBundleDocumentTypes": [pages("HTML Document", "public.html"), pages("XHTML document", "public.xhtml")],
            "NSUserActivityTypes": ["NSUserActivityTypeBrowsingWeb"],
        ]
        #expect(new == shipped)
    }

    @Test func signsAdHocThroughCodesignAndRegistersThroughLsregisterWithFixedPaths() throws {
        defer { scene.remove() }
        _ = try turnOn()
        #expect(mac.calls.map(\.tool.path) == [
            "/usr/bin/codesign",
            "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework"
                + "/Versions/A/Support/lsregister",
        ])
        #expect(Array(mac.calls[0].arguments.prefix(3)) == ["--force", "--sign", "-"])
        #expect(mac.calls[0].arguments.last?.hasSuffix("/tmp.noindex/router.\(getpid())/Brave Link Router.app") == true)
        #expect(mac.calls[1].arguments == ["-f", app.path])
    }

    @Test func anAppThatFailsItsSignatureCheckIsNeverPutInPlace() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        scene.verifier.rejectsAdHocApps = true
        #expect(refusal { _ = try turnOn() }?.hasPrefix("the built app failed its signature check.") == true)
        #expect(scene.text(of: program) == "old router" && mac.quitRequests == 0)
        scene.verifier.rejectsAdHocApps = false
        mac.refusesToSign = true
        #expect(refusal { _ = try turnOn() }?.hasPrefix("the router could not be signed.") == true)
        #expect(scene.text(of: program) == "old router" && scene.names(in: locations.updateWork).isEmpty)
        #expect(scene.log.contains("Installing the link router failed: the router could not be signed."))
    }

    @Test func anInstalledAppThatFailsItsCheckIsTakenOutAndTheOldRouterIsPutBack() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        scene.verifier.rejectsAdHocAppsIn = locations.launchers
        #expect(refusal { _ = try turnOn() } == "the installed app failed its signature check. "
            + "the fake ad hoc signature is missing. The router that was there before was put back.")
        #expect(scene.text(of: program) == "old router")
        #expect(InfoPlist.text("CFBundleIdentifier", ofApp: app) == "local.brave-profiles.link-router")
        #expect(scene.names(in: locations.updateWork).isEmpty && mac.toolNames == ["codesign"])
    }

    @Test func anInstalledAppThatFailsItsCheckDoesNotStayWhenThereWasNoRouterBefore() throws {
        defer { scene.remove() }
        scene.verifier.rejectsAdHocAppsIn = locations.launchers
        #expect(refusal { _ = try turnOn() }?.hasSuffix("It was removed again.") == true)
        #expect(!scene.exists(app) && !scene.exists(locations.router))
    }

    @Test func theStateSaysWhenTheInstalledRouterWasNotBuiltFromTheShippedProgram() throws {
        defer { scene.remove() }
        #expect(try router.state(comparedWith: scene.builtLinkRouter).differsFromShipped == false)
        try scene.makeRouterAsTheBashInstallerDid()
        #expect(try router.state(comparedWith: scene.builtLinkRouter).differsFromShipped)
        #expect(try router.state().differsFromShipped == false)
        _ = try turnOn()
        #expect(try router.state(comparedWith: scene.builtLinkRouter).differsFromShipped == false)
        try scene.write("a newer link router program", to: scene.builtLinkRouter)
        #expect(try router.state(comparedWith: scene.builtLinkRouter).differsFromShipped)
    }

    @Test func replacesABashMadeRouterQuitsARunningOneAndKeepsTheSettings() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        mac.routerIsRunning = true
        _ = try turnOn()
        #expect(mac.quitRequests == 1 && scene.text(of: program) == "the link router program")
        #expect(scene.text(of: locations.router.appendingPathComponent("order")) == "Work\n")
        #expect(router.settings.switcherSeconds == 1.5)
    }

    @Test func aRouterThatDoesNotQuitStaysAsItIs() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        mac.routerIsRunning = true
        mac.routerRefusesToQuit = true
        let stillRuns = "the router is still running and did not quit. Quit it in Activity Monitor, then try again."
        #expect(refusal { _ = try turnOn() } == stillRuns)
        #expect(refusal { _ = try router.turnOff(userSaysAnotherBrowserIsTheDefault: true) } == stillRuns)
        #expect(scene.text(of: program) == "old router")
    }

    @Test func anotherAppUnderTheRoutersNameIsLeftAlone() throws {
        defer { scene.remove() }
        try scene.makeApp(at: app, identifier: "com.example.other")
        try FileManager.default.createDirectory(at: locations.base, withIntermediateDirectories: true)
        let before = scene.everyPathButTheLog()
        #expect(refusal { _ = try turnOn() } == "\"\(app.path)\" exists and is not this router. It is left alone.")
        #expect(refusal { _ = try router.turnOff(userSaysAnotherBrowserIsTheDefault: true) }
            == "\"\(app.path)\" exists and is not this router. It is left alone.")
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func aFailedRegistrationIsReportedAndTheAppStays() throws {
        defer { scene.remove() }
        mac.refusesToRegister = true
        #expect(try turnOn().isRegistered == false)
        #expect(scene.exists(program))
    }

    @Test func aMissingProgramIsNamed() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.builtLinkRouter)
        #expect(refusal { _ = try turnOn() } == "the LinkRouter program was not found at \(scene.builtLinkRouter.path).")
        #expect(mac.calls.isEmpty)
    }

    @Test func turningOffRemovesTheAppAndKeepsEverySettingsFile() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        try setDefaultBrowser(otherBrowser)
        let done = try router.turnOff(userSaysAnotherBrowserIsTheDefault: false)
        #expect(done.appWasFound && done.keptSettingsFolder == locations.router && !scene.exists(app))
        #expect(scene.names(in: locations.router) == ["order", "switcher-seconds"])
        #expect(mac.calls.map(\.arguments) == [["-u", app.path]])
        #expect(try router.turnOff(userSaysAnotherBrowserIsTheDefault: false).appWasFound == false)
    }

    @Test func turningOffIsRefusedWhileTheRouterIsTheDefaultBrowser() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        try setDefaultBrowser(app)
        #expect(try router.state() == RouterState(app: app, isInstalled: true, isRunning: false, defaultBrowser: .router,
                                                  differsFromShipped: false))
        let reason = try #require(refusal { _ = try router.turnOff(userSaysAnotherBrowserIsTheDefault: true) })
        #expect(reason.hasPrefix("Brave Link Router is still the default browser."))
        #expect(scene.exists(program) && mac.calls.isEmpty)
    }

    @Test func anUnreadableDefaultBrowserNeedsTheUsersWord() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        #expect(try router.state().defaultBrowser == .unknown)
        #expect(refusal { _ = try router.turnOff(userSaysAnotherBrowserIsTheDefault: false) }
            == "the default browser could not be read and was not confirmed. Nothing was changed.")
        #expect(scene.exists(program))
        #expect(try router.turnOff(userSaysAnotherBrowserIsTheDefault: true).appWasFound)
    }

    @Test func theDefaultBrowserIsReadForBothKindsOfWebLinkAndComparedWithTheRouter() throws {
        defer { scene.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        try scene.makeApp(at: otherBrowser, identifier: "com.example.browser")
        let browser = DefaultBrowser(locations: locations, openers: mac)
        mac.appsOpeningWebLinks = ["http": otherBrowser, "https": otherBrowser]
        #expect(browser.state == .anotherBrowser)
        mac.appsOpeningWebLinks = ["http": otherBrowser, "https": app]
        #expect(browser.state == .router)
        mac.appsOpeningWebLinks = ["http": otherBrowser]
        #expect(browser.state == .unknown)
        let movedRouter = scene.root.appendingPathComponent("elsewhere/Router.app", isDirectory: true)
        try scene.makeApp(at: movedRouter, identifier: "local.brave-profiles.link-router")
        mac.appsOpeningWebLinks = ["http": movedRouter, "https": otherBrowser]
        #expect(browser.state == .router)
        mac.appsOpeningWebLinks = ["http": scene.root.appendingPathComponent("gone.app"), "https": otherBrowser]
        #expect(browser.state == .unknown)
    }
}

@Suite struct RouterSettingsTests {
    let scene: ProfileScene
    let settings: RouterSettings
    let folder: URL

    init() throws {
        scene = try ProfileScene()
        folder = scene.locations.router
        settings = RouterSettings(folder: folder)
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test(arguments: [("0", 0.0), ("5", 5.0), ("1.5", 1.5), ("2,25", 2.25), ("0.125", 0.125), ("  3  \nrest", 3.0)])
    func readsSwitcherSecondsAsTheRouterAlwaysDid(_ text: String, _ seconds: Double) throws {
        defer { scene.remove() }
        try scene.write(text, to: folder.appendingPathComponent("switcher-seconds"))
        #expect(settings.switcherSeconds == seconds)
    }

    @Test(arguments: ["6", "5.5", "-1", "1.2345", "10", "abc", "1.", ".5", ""])
    func anythingElseMeansFiveSeconds(_ text: String) throws {
        defer { scene.remove() }
        try scene.write(text, to: folder.appendingPathComponent("switcher-seconds"))
        #expect(settings.switcherSeconds == 5)
    }

    @Test func withoutFilesTheUsualValuesHold() {
        defer { scene.remove() }
        #expect(settings.switcherSeconds == 5 && settings.profileOrder.isEmpty && settings.defaultProfile == nil)
    }

    @Test(arguments: [(0.0, "0\n"), (5.0, "5\n"), (1.5, "1.5\n"), (0.125, "0.125\n"), (2.250, "2.25\n"),
                      (1.23456, "1.235\n"), (4.9996, "5\n"), (0.0004, "0\n"), (1.0 / 3, "0.333\n")])
    func writesSwitcherSecondsInTheFormTheRouterReads(_ seconds: Double, _ text: String) throws {
        defer { scene.remove() }
        try settings.setSwitcherSeconds(seconds)
        #expect(scene.text(of: folder.appendingPathComponent("switcher-seconds")) == text)
        #expect(abs(settings.switcherSeconds - seconds) < 0.0006)
    }

    @Test(arguments: [-0.5, 5.001, 6, Double.nan, Double.infinity])
    func refusesSwitcherSecondsOutsideTheRule(_ seconds: Double) throws {
        defer { scene.remove() }
        #expect(refusal { try settings.setSwitcherSeconds(seconds) }
            == "the switcher time is a number from 0 to 5.")
        #expect(!scene.exists(folder))
    }

    @Test func readsAndWritesTheOrderAndTheDefaultProfile() throws {
        defer { scene.remove() }
        let work = try scene.name("Work")
        let clientA = try scene.name("Client A")
        try settings.setProfileOrder([clientA, work])
        try settings.setDefaultProfile(work)
        #expect(scene.text(of: folder.appendingPathComponent("order")) == "Client A\nWork\n")
        #expect(scene.text(of: folder.appendingPathComponent("default-copy")) == "Work\n")
        #expect(settings.profileOrder == [clientA, work] && settings.defaultProfile == work)
        #expect(scene.permissions(of: folder) == 0o700)
        #expect(scene.permissions(of: folder.appendingPathComponent("order")) == 0o600)
        #expect(scene.names(in: folder) == ["default-copy", "order"])
        try settings.setProfileOrder([])
        try settings.setDefaultProfile(nil)
        #expect(scene.names(in: folder).isEmpty && settings.defaultProfile == nil)
    }

    @Test func linesThatCannotBeProfileNamesAreSkippedWhenReading() throws {
        defer { scene.remove() }
        try scene.write("../Work\n\n  Work  \nnot/a/name\nClient A\n", to: folder.appendingPathComponent("order"))
        try scene.write("../Work\n", to: folder.appendingPathComponent("default-copy"))
        #expect(settings.profileOrder.map(\.text) == ["Work", "Client A"])
        #expect(settings.defaultProfile == nil)
    }

    @Test func aFileThatIsALinkOrTooLargeIsNotRead() throws {
        defer { scene.remove() }
        try scene.write("Work\n", to: scene.outside.appendingPathComponent("order"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("order"),
                                                   withDestinationURL: scene.outside.appendingPathComponent("order"))
        try scene.write(String(repeating: "Work\n", count: 1000), to: folder.appendingPathComponent("default-copy"))
        #expect(settings.profileOrder.isEmpty && settings.defaultProfile == nil)
    }

    @Test func theOtherSmallFilesHoldExactly4096BytesAtMost() throws {
        defer { scene.remove() }
        let order = folder.appendingPathComponent("order")
        let names = Array(repeating: try scene.name(String(repeating: "a", count: 31)), count: 128)
        try settings.setProfileOrder(names)
        #expect(Files.size(of: order) == 4096 && settings.profileOrder == names)
        #expect(refusal { try settings.setProfileOrder(names + [names[0]]) }
            == "order would be larger than 4096 bytes.")
        try scene.write((scene.text(of: order) ?? "") + "\n", to: order)
        #expect(settings.profileOrder.isEmpty)
        try scene.write("Work\n" + String(repeating: "\n", count: 4091), to: folder.appendingPathComponent("default-copy"))
        #expect(settings.defaultProfile?.text == "Work")
        try scene.write("Work\n" + String(repeating: "\n", count: 4092), to: folder.appendingPathComponent("default-copy"))
        #expect(settings.defaultProfile == nil)
    }

    @Test func anOrderTooLongToBeReadBackIsRefused() throws {
        defer { scene.remove() }
        let names = try (0..<200).map { try scene.name("Profile with a long name \($0)") }
        #expect(refusal { try settings.setProfileOrder(names) } == "order would be larger than 4096 bytes.")
        #expect(!scene.exists(folder.appendingPathComponent("order")))
    }
}
