import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct AppSupportTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try #require(ProfileName("Work"))
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }
    private var profiles: Profiles { scene.profiles }
    private var router: RouterSetup { RouterSetup(mac: scene.mac) }
    private var updates: Updates { Updates(mac: scene.mac) }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test func theVersionIsThreeNumbers() {
        #expect(ProductVersion.text.wholeMatch(of: #/[0-9]+\.[0-9]+\.[0-9]+/#) != nil)
    }

    @Test func aColourIsBuiltFromItsThreeParts() {
        #expect(IconColour(red: 0.2, green: 0.4, blue: 0.8) == IconColour("#3366CC"))
        #expect(IconColour(red: -1, green: 2, blue: 0.5).text == "#00FF80")
        let blue = IconColour(red: 0.2, green: 0.4, blue: 0.8)
        #expect(IconColour(red: blue.red, green: blue.green, blue: blue.blue) == blue)
    }

    @Test func openingAProfileBringsItsLauncherToTheFront() throws {
        defer { scene.remove() }
        try profiles.open(work)
        #expect(scene.apps.broughtToFront == [locations.launcher(of: work)])
        scene.apps.refusesToOpen = true
        #expect(refusal { try profiles.open(work) } != nil)
    }

    @Test func quittingAProfileAsksItsAppCopyToQuit() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        try profiles.quit(work)
        #expect(scene.apps.askedToQuit == [locations.appCopy(of: work)] && scene.apps.running.isEmpty)
    }

    @Test func aProfileThatDoesNotQuitIsNamed() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        scene.apps.refusesToQuit = true
        #expect(refusal { try profiles.quit(work) } == "Brave Work did not quit. Quit it yourself, then try again.")
    }

    @Test func theRouterAsksMacOSToBecomeTheDefaultBrowser() throws {
        defer { scene.remove() }
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        #expect(try router.askToBeTheDefaultBrowser() == .router)
        #expect(scene.system.askedToOpenWebLinks == [locations.routerApp])
    }

    @Test func aUserWhoKeepsTheOtherBrowserIsToldThatNothingChanged() throws {
        defer { scene.remove() }
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        scene.system.userKeepsTheOtherBrowser = true
        let said = refusal { _ = try router.askToBeTheDefaultBrowser() }
        #expect(said?.hasPrefix("macOS did not make Brave Link Router the default browser: ") == true)
    }

    @Test func onlyAnInstalledRouterAsksToBecomeTheDefaultBrowser() throws {
        defer { scene.remove() }
        #expect(refusal { _ = try router.askToBeTheDefaultBrowser() }
            == "the link router is not installed. Install it first.")
        #expect(scene.system.askedToOpenWebLinks.isEmpty)
    }

    @Test func theStateNamesProgramsAndLaunchersThatDifferApart() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let state = try updates.state(comparedWith: scene.shipped)
        #expect(state.installedProgramsThatDiffer
            == [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter])
        #expect(state.launchersThatDiffer == [locations.launcher(of: work)])
        #expect(state.installedPartsThatDiffer == state.installedProgramsThatDiffer + state.launchersThatDiffer)
    }
}
