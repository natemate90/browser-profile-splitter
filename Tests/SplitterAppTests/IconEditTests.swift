import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct IconEditTests {
    let app: AppScene
    let copy: URL

    init() throws {
        app = try AppScene()
        copy = app.locations.appCopy(of: app.work)
        try app.scene.makeMaster()
        _ = try app.scene.profiles.add(NewProfile(name: app.work, colour: try app.scene.colour("#3366CC")),
                                       launcher: app.scene.launcherProgram)
    }

    private func model() throws -> IconEditModel {
        IconEditModel(item: try app.item(named: "Work"), services: app.services, longWork: app.longWork)
    }

    private var storedColour: String? { (try? app.item(named: "Work"))?.summary.colour?.text }

    @Test func theSheetStartsWithWhatTheProfileHasNow() throws {
        defer { app.remove() }
        let model = try model()
        #expect(model.colour.text == "#3366CC" && model.label == "Work" && !model.hasLogo && !model.isRunning)
        #expect(model.canSave && model.labelProblem == nil)
        #expect(model.title == "Icon of Brave Work" && model.buttonTitle == "Save")
    }

    @Test func aLabelThatBreaksTheRuleCannotBeSaved() throws {
        defer { app.remove() }
        let model = try model()
        model.label = ""
        #expect(!model.canSave && model.labelProblem != nil)
        model.label = "Not/allowed"
        #expect(!model.canSave)
    }

    @Test func savingStoresTheNewColourAndLabelOfAClosedProfile() async throws {
        defer { app.remove() }
        let model = try model()
        model.colour = try app.scene.colour("#22AA44")
        model.label = "Lab"
        #expect(await model.save())
        let item = try app.item(named: "Work")
        #expect(item.summary.colour?.text == "#22AA44" && item.summary.label?.text == "Lab")
        #expect(app.scene.apps.askedToQuit.isEmpty && model.activity.problem == nil)
    }

    @Test func savingNeverQuitsARunningProfile() async throws {
        defer { app.remove() }
        let model = try model()
        app.scene.apps.running = [copy]
        model.colour = try app.scene.colour("#22AA44")
        #expect(await model.save() == false)
        #expect(model.activity.problem == "Quit Brave Work first, so its app copy can be replaced.")
        #expect(model.isRunning && app.scene.apps.askedToQuit.isEmpty && storedColour == "#3366CC")
        #expect(model.buttonTitle == "Quit and Reopen Brave Work")
    }

    @Test func quitAndReopenQuitsTheProfileSavesAndOpensItAgain() async throws {
        defer { app.remove() }
        app.scene.apps.running = [copy]
        let model = try model()
        let opensBefore = app.scene.apps.broughtToFront.count
        #expect(model.isRunning)
        model.colour = try app.scene.colour("#22AA44")
        #expect(await model.quitSaveAndReopen())
        #expect(app.scene.apps.askedToQuit == [copy] && storedColour == "#22AA44")
        #expect(app.scene.apps.broughtToFront.count == opensBefore + 1)
        #expect(app.scene.apps.broughtToFront.last == app.locations.launcher(of: app.work))
    }

    @Test func quitAndReopenAlsoQuitsAnotherProcessStartedFromTheCopy() async throws {
        defer { app.remove() }
        app.scene.apps.running = [copy]
        app.scene.apps.inUseByOtherProcesses = [copy]
        let model = try model()
        model.colour = try app.scene.colour("#22AA44")
        #expect(await model.quitSaveAndReopen())
        #expect(storedColour == "#22AA44")
    }

    @Test func aProfileThatDoesNotQuitKeepsItsIcon() async throws {
        defer { app.remove() }
        app.scene.apps.running = [copy]
        app.scene.apps.refusesToQuit = true
        let model = try model()
        model.colour = try app.scene.colour("#22AA44")
        #expect(await model.quitSaveAndReopen() == false)
        #expect(model.activity.problem == "Brave Work did not quit. Quit it yourself, then try again.")
        #expect(storedColour == "#3366CC" && model.isRunning)
    }

    @Test func aProfileIsOpenedAgainEvenWhenTheNewIconFails() async throws {
        defer { app.remove() }
        app.scene.apps.running = [copy]
        let model = try model()
        let opensBefore = app.scene.apps.broughtToFront.count
        try FileManager.default.removeItem(at: app.locations.master)
        #expect(await model.quitSaveAndReopen() == false)
        #expect(model.activity.problem != nil && app.scene.apps.broughtToFront.count == opensBefore + 1)
    }

    @Test func aRunningProfileIsNotQuitWhileOtherLongWorkRuns() async throws {
        defer { app.remove() }
        app.scene.apps.running = [copy]
        let model = try model()
        #expect(app.longWork.begin("Updating Brave"))
        #expect(await model.quitSaveAndReopen() == false)
        #expect(app.scene.apps.askedToQuit.isEmpty && app.longWork.running == "Updating Brave")
    }

    @Test func aNewLogoIsStoredAndCanBeRemovedAgain() async throws {
        defer { app.remove() }
        let file = app.scene.root.appendingPathComponent("net/mine.png")
        try app.scene.write(try TestPicture.png(width: 300, height: 300), to: file)
        let adding = try model()
        await adding.logoPicker.useFile(.success(file))
        #expect(await adding.save())
        #expect(try app.item(named: "Work").summary.hasLogo)
        let removing = try model()
        #expect(removing.hasLogo)
        removing.removesLogo = true
        #expect(await removing.save())
        #expect(try !app.item(named: "Work").summary.hasLogo)
    }
}
