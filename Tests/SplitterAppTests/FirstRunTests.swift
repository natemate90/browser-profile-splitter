import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct FirstRunTests {
    let app: AppScene

    init() throws {
        app = try AppScene()
    }

    @Test func aMacWithoutProfilesGetsTheWelcomeScreen() async {
        defer { app.remove() }
        let model = AppModel(services: app.services)
        #expect(model.screen == .loading && !model.showsMainWindow)
        await model.start()
        #expect(model.screen == .welcome && model.pane == .profiles)
        model.showMainWindow()
        #expect(model.screen == .main && model.showsMainWindow)
    }

    @Test func anExistingInstallGoesStraightToTheMainWindowAndIsNotTouched() async throws {
        defer { app.remove() }
        try app.scene.makeEverythingAsTheBashScriptsDid()
        let before = app.scene.everyPathButTheLog()
        let model = AppModel(services: app.services)
        await model.start()
        #expect(model.screen == .main && model.profiles.items.map(\.title) == ["Brave Client A", "Brave Work"])
        #expect(model.links.isInstalled && model.updates.hasBrave && model.installedParts.needsUpdate)
        #expect(app.scene.everyPathButTheLog() == before && !app.scene.exists(app.locations.launcherLog))
    }

    @Test func dataKeptWithoutAnyProfileStillGetsTheWelcomeScreen() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks of Work\n", to: app.scene.bookmarks(of: app.work))
        let model = AppModel(services: app.services)
        await model.start()
        #expect(model.screen == .welcome && model.profiles.items.count == 1)
    }

    @Test func aListThatCannotBeReadShowsTheMainWindowWithTheProblem() async {
        defer { app.remove() }
        app.scene.userID = 0
        let model = AppModel(services: app.services)
        await model.start()
        #expect(model.screen == .main && model.profiles.activity.problem == "This must not run as root.")
    }

    @Test func theWelcomeScreenLeadsFromTheFirstProfileToTheMainWindow() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        let model = AppModel(services: app.services)
        await model.start()
        #expect(model.screen == .welcome && model.updates.hasBrave)
        model.pane = .updates
        #expect(model.welcomeTurnsDailyCheckOn && !model.updates.dailyCheckIsOn)
        await model.startAddingProfile()
        let sheet = try #require(model.profiles.newProfile)
        #expect(model.pane == .profiles && model.screen == .welcome)
        #expect(model.updates.dailyCheckIsOn && app.scene.system.jobIsLoaded)
        #expect(UpdateWatch(locations: app.locations, now: app.scene.now).advice.problem == nil)
        sheet.name = "Work"
        await sheet.checkName()
        let added = try #require(await sheet.add())
        await model.profileWasAdded(added, usingKeptData: false)
        #expect(model.screen == .main && model.pane == .profiles && model.profiles.selection == "Work")
        #expect(model.profiles.items.map(\.title) == ["Brave Work"] && model.profiles.notice?.contains("Sync") == true)
        #expect(!model.installedParts.needsUpdate)
    }

    @Test func theWelcomeScreenLeavesTheDailyCheckOffWhenTheUserSaysSo() async throws {
        defer { app.remove() }
        let model = AppModel(services: app.services)
        await model.start()
        model.welcomeTurnsDailyCheckOn = false
        await model.startAddingProfile()
        #expect(model.profiles.newProfile != nil && !model.updates.dailyCheckIsOn && !app.scene.system.jobIsLoaded)
    }

    @Test func theFirstProfileWaitsWhenTheDailyCheckCannotBeTurnedOn() async throws {
        defer { app.remove() }
        app.scene.system.refusesToLoad = true
        let model = AppModel(services: app.services)
        await model.start()
        await model.startAddingProfile()
        #expect(model.profiles.newProfile == nil && model.screen == .welcome)
        #expect(model.updates.dailyCheck.problem?.hasPrefix("macOS refused to load the daily run.") == true)
    }

    @Test func aNewProfileFromTheMainWindowLeavesTheDailyCheckAsItIs() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let model = AppModel(services: app.services)
        await model.start()
        await model.startAddingProfile()
        #expect(model.screen == .main && model.profiles.newProfile != nil && !app.scene.system.jobIsLoaded)
    }

    @Test func checkingForUpdatesFromTheMenuShowsTheUpdatesPane() async {
        defer { app.remove() }
        let script = ScriptedUpdates.Script()
        script.outcome = .updateAvailable(version: "1.101.6")
        let scene = app.scene
        app.updates = { ScriptedUpdates(script: script, real: Updates(mac: scene.mac), messages: $0) }
        let model = AppModel(services: app.services)
        await model.start()
        await model.checkForUpdates()
        #expect(model.screen == .main && model.pane == .updates && script.checkOnlyAsked == [true])
        #expect(model.updates.outcome == "Brave 1.101.6 is available. Click \"Update Now\" to fetch it.")
    }

    @Test func afterAnUninstallTheWelcomeScreenComesBack() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let model = AppModel(services: app.services)
        await model.start()
        #expect(model.screen == .main)
        let removal = RemovalModel(of: .everything, services: app.services, longWork: model.longWork)
        await removal.showPlan()
        await removal.remove()
        await model.showWelcomeAgain()
        #expect(removal.isDone && model.screen == .welcome)
    }

    @Test func theStoragePlacesShownAreTheOnesTheCoreUses() {
        defer { app.remove() }
        #expect(app.services.places.everythingElse == app.locations.base)
        #expect(app.services.places.dailyCheck == app.locations.updateAgent)
    }

    @Test func aProblemStartsWithACapitalUnlessItsFirstWordIsWrittenSmall() {
        defer { app.remove() }
        #expect(PlainText.sentence("the router did not quit.") == "The router did not quit.")
        #expect(PlainText.sentence("macOS refused it.") == "macOS refused it.")
        #expect(PlainText.size(nil) == "size unknown")
        #expect(PlainText.counted(1, "item", "items") == "1 item" && PlainText.counted(0, "item", "items") == "0 items")
        #expect(PlainText.brave("158.1.100.59") == "Brave 1.100.59")
    }
}
