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
        let model = AppModel(core: app.core)
        #expect(model.screen == .loading)
        await model.start()
        #expect(model.screen == .welcome && model.pane == .profiles)
        model.showMainWindow()
        #expect(model.screen == .main)
    }

    @Test func anExistingInstallGoesStraightToTheMainWindowAndIsNotTouched() async throws {
        defer { app.remove() }
        try app.scene.makeEverythingAsTheBashScriptsDid()
        let before = app.scene.everyPathButTheLog()
        let model = AppModel(core: app.core)
        await model.start()
        #expect(model.screen == .main && model.profiles.rows.map(\.title) == ["Brave Client A", "Brave Work"])
        #expect(model.links.isInstalled && model.updates.hasBrave && model.installedParts.needsUpdate)
        #expect(app.scene.everyPathButTheLog() == before && !app.scene.exists(app.locations.launcherLog))
    }

    @Test func dataKeptWithoutAnyProfileStillGetsTheWelcomeScreen() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks of Work\n", to: app.scene.bookmarks(of: app.work))
        let model = AppModel(core: app.core)
        await model.start()
        #expect(model.screen == .welcome && model.profiles.rows.count == 1)
    }

    @Test func aListThatCannotBeReadShowsTheMainWindowWithTheProblem() async {
        defer { app.remove() }
        app.scene.userID = 0
        let model = AppModel(core: app.core)
        await model.start()
        #expect(model.screen == .main && model.profiles.activity.problem == "This must not run as root.")
    }

    @Test func afterAnUninstallTheWelcomeScreenComesBack() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let model = AppModel(core: app.core)
        await model.start()
        #expect(model.screen == .main)
        let removal = RemovalModel.ofEverything(core: app.core)
        await removal.load()
        await removal.remove()
        await model.showWelcomeAgain()
        #expect(removal.isDone && model.screen == .welcome)
    }

    @Test func theProgramsTheAppShipsSitNextToItsOwnProgram() {
        defer { app.remove() }
        let folder = URL(fileURLWithPath: "/Applications/Example.app/Contents/MacOS", isDirectory: true)
        let shipped = BundledPrograms(folder: folder).shipped
        #expect(shipped.psplit.path == "/Applications/Example.app/Contents/MacOS/psplit")
        #expect(shipped.launcher.path == "/Applications/Example.app/Contents/MacOS/Launcher")
        #expect(shipped.linkRouter.path == "/Applications/Example.app/Contents/MacOS/LinkRouter")
        #expect(BundledPrograms.ofThisApp.shipped.psplit.lastPathComponent == "psplit")
    }

    @Test func aProblemStartsWithACapitalUnlessItsFirstWordIsWrittenSmall() {
        defer { app.remove() }
        #expect(PlainText.sentence("the router did not quit.") == "The router did not quit.")
        #expect(PlainText.sentence("macOS refused it.") == "macOS refused it.")
        #expect(PlainText.size(nil) == "size unknown")
    }
}
