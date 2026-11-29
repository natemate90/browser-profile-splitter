import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct LinksTests {
    let app: AppScene
    let model: LinksModel

    init() throws {
        app = try AppScene()
        model = LinksModel(services: app.services, longWork: app.longWork)
    }

    private var routerApp: URL { app.locations.routerApp }
    private var stored: RouterSettings { RouterSettings(folder: app.locations.router) }

    private func makeProfiles(_ names: String...) throws {
        try names.forEach { try app.scene.makeProfileAsTheBashInstallerDid($0) }
    }

    @Test func aMacWithoutTheRouterSaysSo() async {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.isInstalled && !model.isDefaultBrowser && model.statusText == "Not installed")
        #expect(model.defaultBrowserText == "macOS did not say" && model.activity.problem == nil)
    }

    @Test func theSwitchInstallsTheRouterFromTheProgramTheAppShips() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.refresh()
        await model.setInstalled(true)
        #expect(model.isInstalled && model.statusText == "Installed. It starts at the next link.")
        #expect(model.defaultBrowserText == "Another browser" && model.notice == LinksModel.stepsAfterInstalling)
        #expect(app.scene.text(of: routerApp.appendingPathComponent("Contents/MacOS/brave-link-router"))
            == "the link router program")
        app.scene.system.routerIsRunning = true
        await model.refresh()
        #expect(model.statusText == "Installed and running")
    }

    @Test func aRouterThatCannotBeInstalledIsReportedAndTheSwitchStaysOff() async {
        defer { app.remove() }
        app.scene.system.refusesToSign = true
        await model.setInstalled(true)
        #expect(!model.isInstalled && model.notice == nil)
        #expect(model.activity.problem?.hasPrefix("The router could not be signed.") == true)
    }

    @Test func makeDefaultAsksMacOSAndShowsTheAnswer() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.setInstalled(true)
        #expect(model.notice == LinksModel.stepsAfterInstalling)
        await model.makeDefaultBrowser()
        #expect(app.scene.system.askedToOpenWebLinks == [routerApp])
        #expect(model.isDefaultBrowser && model.defaultBrowserText == "Brave Link Router" && model.activity.problem == nil)
        #expect(model.notice == nil)
    }

    @Test func theStepsAfterInstallingGoAwayOnceTheRouterIsTheDefaultBrowser() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.setInstalled(true)
        await model.refresh()
        #expect(model.notice == LinksModel.stepsAfterInstalling)
        app.scene.system.appsOpeningWebLinks = ["http": routerApp, "https": routerApp]
        await model.refresh()
        #expect(model.isDefaultBrowser && model.notice == nil)
    }

    @Test func aUserWhoKeepsTheOtherBrowserSeesThatNothingChanged() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.setInstalled(true)
        app.scene.system.userKeepsTheOtherBrowser = true
        await model.makeDefaultBrowser()
        #expect(!model.isDefaultBrowser)
        #expect(model.activity.problem?.hasPrefix("macOS did not make Brave Link Router the default browser: ") == true)
    }

    @Test func theSwitchDoesNotRemoveARouterThatIsTheDefaultBrowser() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        await model.makeDefaultBrowser()
        await model.setInstalled(false)
        #expect(model.isInstalled && app.scene.exists(routerApp) && !model.isAskingWhetherAnotherBrowserIsTheDefault)
        #expect(model.activity.problem == "\(StopReason.routerIsDefaultBrowser.sentence) Nothing was changed.")
    }

    @Test func theSwitchRemovesTheRouterWhenAnotherBrowserIsTheDefault() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.setInstalled(true)
        await model.setSwitcherSeconds(2)
        await model.setInstalled(false)
        #expect(!model.isInstalled && !app.scene.exists(routerApp) && model.activity.problem == nil)
        #expect(model.notice == "The link router is removed. Its settings and the click log are kept.")
        #expect(stored.switcherSeconds == 2)
    }

    @Test func theSwitchAsksFirstWhenMacOSDoesNotNameTheDefaultBrowser() async {
        defer { app.remove() }
        await model.setInstalled(true)
        await model.setInstalled(false)
        #expect(model.isAskingWhetherAnotherBrowserIsTheDefault && model.isInstalled && app.scene.exists(routerApp))
        await model.removeAfterTheUserSaidAnotherBrowserIsTheDefault()
        #expect(!model.isInstalled && !app.scene.exists(routerApp))
    }

    @Test func theSwitcherTimeIsStoredAndReadBack() async {
        defer { app.remove() }
        await model.refresh()
        #expect(model.settings.switcherSeconds == 5 && model.switcherChoices.count == 11)
        await model.setSwitcherSeconds(0)
        #expect(model.settings.switcherSeconds == 0 && stored.switcherSeconds == 0)
        await model.setSwitcherSeconds(7)
        #expect(model.activity.problem == "The switcher time is a number from 0 to 5." && stored.switcherSeconds == 0)
    }

    @Test func aSwitcherTimeTypedByHandStaysAChoice() async throws {
        defer { app.remove() }
        try stored.setSwitcherSeconds(1.2)
        await model.refresh()
        #expect(model.switcherChoices.contains(1.2) && model.switcherChoices == model.switcherChoices.sorted())
        #expect(LinksModel.switcherText(for: 0) == "Off" && LinksModel.switcherText(for: 1) == "1 second")
        #expect(LinksModel.switcherText(for: 2.5) == "\(2.5.formatted()) seconds")
    }

    @Test func theOrderListsEveryProfileStoredOnesFirst() async throws {
        defer { app.remove() }
        try makeProfiles("Work", "Personal", "Client A")
        try stored.setProfileOrder([app.work, try app.scene.name("Gone")])
        await model.refresh()
        #expect(model.settings.order.map(\.text) == ["Work", "Client A", "Personal"])
    }

    @Test func draggingAProfileStoresTheNewOrder() async throws {
        defer { app.remove() }
        try makeProfiles("Work", "Personal", "Client A")
        await model.refresh()
        #expect(model.settings.order.map(\.text) == ["Client A", "Personal", "Work"])
        await model.moveProfiles(from: IndexSet(integer: 2), to: 0)
        #expect(model.settings.order.map(\.text) == ["Work", "Client A", "Personal"])
        #expect(stored.profileOrder.map(\.text) == ["Work", "Client A", "Personal"])
        await model.moveProfiles(from: IndexSet(integer: 0), to: 3)
        #expect(stored.profileOrder.map(\.text) == ["Client A", "Personal", "Work"])
    }

    @Test func aProfileMovesUpAndDownByOnePlaceWithoutDragging() async throws {
        defer { app.remove() }
        try makeProfiles("Work", "Personal", "Client A")
        await model.refresh()
        #expect(!model.canMove("Client A", by: -1) && model.canMove("Client A", by: 1))
        #expect(!model.canMove("Work", by: 1) && !model.canMove(nil, by: 1) && !model.canMove("Gone", by: 1))
        await model.move("Client A", by: 1)
        #expect(stored.profileOrder.map(\.text) == ["Personal", "Client A", "Work"])
        await model.move("Work", by: -1)
        #expect(stored.profileOrder.map(\.text) == ["Personal", "Work", "Client A"])
        await model.move("Client A", by: 1)
        await model.move("Personal", by: -1)
        #expect(stored.profileOrder.map(\.text) == ["Personal", "Work", "Client A"])
    }

    @Test func theDefaultProfileIsStoredByItsNameAndCleared() async throws {
        defer { app.remove() }
        try makeProfiles("Work")
        await model.setDefaultProfile(named: "Work")
        #expect(model.settings.defaultProfile == app.work && stored.defaultProfile == app.work)
        await model.setDefaultProfile(named: "not/a/name")
        #expect(model.settings.defaultProfile == nil && stored.defaultProfile == nil)
        await model.setDefaultProfile(named: "Work")
        await model.setDefaultProfile(named: nil)
        #expect(model.settings.defaultProfile == nil && stored.defaultProfile == nil)
    }

    @Test func theDefaultProfileChoicesAreTheProfilesAndAStoredNameThatIsNoProfileNow() async throws {
        defer { app.remove() }
        try makeProfiles("Work", "Personal")
        await model.refresh()
        #expect(model.defaultProfileChoices == ["Personal", "Work"])
        try stored.setDefaultProfile(try app.scene.name("Gone"))
        await model.refresh()
        #expect(model.defaultProfileChoices == ["Personal", "Work", "Gone"])
        try stored.setDefaultProfile(app.work)
        await model.refresh()
        #expect(model.defaultProfileChoices == ["Personal", "Work"])
    }
}
