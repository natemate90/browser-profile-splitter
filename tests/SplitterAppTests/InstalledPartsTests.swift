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
        model = InstalledPartsModel(core: app.core)
    }

    private var launcher: URL { app.locations.launcher(of: app.work) }
    private var launcherProgram: URL { launcher.appendingPathComponent("Contents/MacOS/launch") }

    @Test func aMacWithNothingInstalledIsNotAskedToUpdate() async {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.needsUpdate && model.differing == InstalledPartsModel.Found() && model.activity.problem == nil)
    }

    @Test func aProfileAddedByTheAppIsCurrent() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        _ = try app.scene.profiles.add(NewProfile(name: app.work, colour: try app.scene.colour("#3366CC")),
                                       launcher: app.scene.launcherProgram)
        await model.refresh()
        #expect(!model.needsUpdate)
    }

    @Test func aLauncherMadeByTheScriptsDiffersAndIsRenewedWithoutADailyCheck() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(model.needsUpdate && model.differing.all == [launcher] && model.differing.programs.isEmpty)
        await model.update()
        #expect(!model.needsUpdate && model.activity.problem == nil)
        #expect(app.scene.text(of: launcherProgram) == "the launcher program")
        #expect(!app.scene.system.jobIsLoaded && !app.scene.exists(app.locations.programs))
    }

    @Test func aDailyCheckOfTheScriptsIsTakenOverByTheUpdate() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeDailyJobAsTheBashInstallerDid()
        app.scene.system.jobIsLoaded = true
        await model.refresh()
        #expect(model.differing.programs.count == 3 && model.differing.launchers == [launcher])
        await model.update()
        #expect(!model.needsUpdate && app.scene.system.jobIsLoaded && !app.scene.exists(app.locations.bashUpdater))
        #expect(app.scene.text(of: app.locations.installedPsplit) == "the psplit program")
    }

    @Test func installedProgramsOlderThanTheAppsAreReplaced() async throws {
        defer { app.remove() }
        _ = try Updates(mac: app.scene.mac).turnOn(installing: app.scene.shipped)
        await model.refresh()
        #expect(!model.needsUpdate)
        try app.scene.write("a newer psplit program", to: app.scene.builtPsplit)
        await model.refresh()
        #expect(model.differing.all == [app.locations.installedPsplit])
        await model.update()
        #expect(!model.needsUpdate && app.scene.text(of: app.locations.installedPsplit) == "a newer psplit program")
    }

    @Test func aRouterBuiltFromAnotherProgramIsInstalledAgain() async throws {
        defer { app.remove() }
        try app.scene.makeRouterAsTheBashInstallerDid()
        try app.makeAnotherBrowserTheDefault()
        await model.refresh()
        #expect(model.differing.all == [app.locations.routerApp])
        await model.update()
        #expect(!model.needsUpdate && model.activity.problem == nil)
        #expect(app.scene.text(of: app.locations.routerApp.appendingPathComponent("Contents/MacOS/brave-link-router"))
            == "the link router program")
    }

    @Test func anUpdateThatFailsIsShownAndThePromptStays() async throws {
        defer { app.remove() }
        try app.scene.makeRouterAsTheBashInstallerDid()
        app.scene.system.refusesToSign = true
        await model.refresh()
        await model.update()
        #expect(model.needsUpdate && model.activity.problem?.hasPrefix("The router could not be signed.") == true)
    }
}
