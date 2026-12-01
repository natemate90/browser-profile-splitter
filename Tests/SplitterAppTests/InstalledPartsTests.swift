import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct InstalledPartsTests {
    let app: AppScene
    let model: InstalledPartsModel

    init() throws {
        app = try AppScene()
        model = InstalledPartsModel(services: app.services, longWork: app.longWork)
    }

    private var launcher: URL { app.locations.launcher(of: app.work) }

    @Test func aMacWithNothingInstalledIsNotAskedToUpdate() async {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.needsUpdate && model.differing.isEmpty && model.activity.problem == nil)
    }

    @Test func oneDifferingPartIsNamedInTheSingularAndReplacedByOneClick() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(model.needsUpdate && model.differing == [launcher])
        #expect(model.sentence == "Finish updating the app: 1 helper program needs replacing.")
        await model.update()
        #expect(!model.needsUpdate && model.activity.problem == nil && !app.longWork.isRunning)
        #expect(app.scene.text(of: launcher.appendingPathComponent("Contents/MacOS/launch")) == "the launcher program")
    }

    @Test func severalDifferingPartsAreNamedInThePlural() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeRouterAsTheBashInstallerDid()
        await model.refresh()
        #expect(model.differing == [launcher, app.locations.routerApp])
        #expect(model.sentence == "Finish updating the app: 2 helper programs need replacing.")
    }

    @Test func anUpdateThatFailsIsShownAndThePromptStays() async throws {
        defer { app.remove() }
        try app.scene.makeRouterAsTheBashInstallerDid()
        app.scene.system.refusesToSign = true
        await model.refresh()
        await model.update()
        #expect(model.needsUpdate && model.activity.problem?.hasPrefix("The router could not be signed.") == true)
    }

    @Test func nothingIsReplacedWhileOtherLongWorkRuns() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(app.longWork.begin("Updating Brave"))
        await model.update()
        #expect(model.needsUpdate && app.scene.text(of: launcher.appendingPathComponent("Contents/MacOS/launch")) == "launch\n")
        #expect(model.activity.problem == "Updating Brave is still running. Wait until it has finished.")
    }
}
