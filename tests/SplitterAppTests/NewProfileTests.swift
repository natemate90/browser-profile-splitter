import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct NewProfileTests {
    let app: AppScene
    let model: NewProfileModel

    init() throws {
        app = try AppScene()
        model = NewProfileModel(core: app.core)
        try app.scene.makeMaster()
    }

    private func type(_ name: String) async {
        model.name = name
        await model.checkName()
    }

    @Test func nothingCanBeAddedBeforeANameIsTypedAndChecked() async {
        defer { app.remove() }
        #expect(!model.canAdd && model.nameProblem == nil && model.request == nil)
        model.name = "Work"
        #expect(!model.canAdd)
        await model.checkName()
        #expect(model.canAdd && model.nameProblem == nil && model.usualLabel == "Work")
    }

    @Test(arguments: ["Work/..", " Work", "Wörk", String(repeating: "a", count: 32)])
    func aNameThatBreaksTheRuleIsRefusedWithTheRule(_ name: String) async {
        defer { app.remove() }
        await type(name)
        #expect(model.nameProblem == "The name may only hold letters, digits, spaces and dashes, 31 characters at most.")
        #expect(!model.canAdd)
    }

    @Test func aNameThatIsTakenIsRefusedWithTheReason() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await type("Work")
        #expect(model.nameProblem?.hasPrefix("A profile named \"Work\" already exists: ") == true)
        #expect(!model.canAdd)
        await type("Personal")
        #expect(model.nameProblem == nil && model.canAdd)
    }

    @Test func aLabelThatBreaksTheRuleStopsTheAdding() async {
        defer { app.remove() }
        await type("Work")
        model.label = "Far too long a label"
        #expect(model.labelProblem == "The label may only hold letters, digits, spaces and dashes, 12 characters at most.")
        #expect(!model.canAdd)
        model.label = "Lab"
        #expect(model.labelProblem == nil && model.canAdd && model.request?.label == IconLabel("Lab"))
    }

    @Test func addingSetsTheProfileUpWithTheChosenColourAndOpensIt() async throws {
        defer { app.remove() }
        await type("Work")
        model.colour = try app.scene.colour("#22AA44")
        let added = try #require(await model.add())
        #expect(added.name == app.work && added.wasOpened && added.reasonTheIconWasNotMade == nil)
        let row = try app.row(named: "Work")
        #expect(row.summary.isComplete && row.summary.colour?.text == "#22AA44" && row.summary.label?.text == "Work")
        #expect(model.activity.problem == nil && !model.activity.isBusy)
    }

    @Test func aFailedAddIsShownAndLeavesNothingBehind() async throws {
        defer { app.remove() }
        try FileManager.default.removeItem(at: app.locations.master)
        await type("Work")
        #expect(await model.add() == nil)
        #expect(model.activity.problem?.hasPrefix("No Brave app passed its signature check.") == true)
        #expect(try app.scene.profiles.list().isEmpty)
    }

    @Test func keptDataIsOnlyUsedWhenTheUserTurnsThatOn() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks of Work\n", to: app.scene.bookmarks(of: app.work))
        await type("Work")
        #expect(model.keptData == app.locations.data(of: app.work) && model.nameProblem == nil)
        #expect(!model.usesKeptData && !model.canAdd && model.request == nil)
        model.usesKeptData = true
        #expect(model.canAdd && model.request?.usesExistingData == true)
        _ = try #require(await model.add())
        #expect(app.scene.bookmarksAreKept(of: "Work"))
        #expect(try app.row(named: "Work").summary.isComplete)
    }

    @Test func aNewNameForgetsTheChoiceToUseKeptData() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks of Work\n", to: app.scene.bookmarks(of: app.work))
        await type("Work")
        model.usesKeptData = true
        await type("Personal")
        #expect(model.keptData == nil && !model.usesKeptData && model.request?.usesExistingData == false)
    }

    @Test func aLogoFromAPNGFileIsGivenToTheNewProfile() async throws {
        defer { app.remove() }
        let file = app.scene.root.appendingPathComponent("net/mine.png")
        try app.scene.write(try TestPicture.png(width: 300, height: 300), to: file)
        await type("Work")
        await model.logoPicker.useFile(.success(file))
        #expect(model.logoPicker.logo?.note.hasPrefix("300 x 300 pixels") == true && model.logoPicker.problem == nil)
        _ = try #require(await model.add())
        #expect(try app.row(named: "Work").summary.hasLogo)
    }

    @Test func aLogoThatCannotBeUsedSaysWhyAndIsNotGiven() async throws {
        defer { app.remove() }
        let file = app.scene.root.appendingPathComponent("net/not-a-picture.png")
        try app.scene.write("text", to: file)
        await model.logoPicker.useFile(.success(file))
        #expect(model.logoPicker.logo == nil)
        #expect(model.logoPicker.problem?.hasPrefix("That cannot be used. That file is not a PNG picture") == true)
        model.logoPicker.website = "  example.com "
        #expect(model.logoPicker.canSearchWebsite)
        await model.logoPicker.searchWebsite()
        #expect(model.logoPicker.logo == nil && model.logoPicker.problem != nil)
        #expect(app.scene.unreachableSites.asked.first == "https://example.com/")
        model.logoPicker.forget()
        #expect(model.logoPicker.problem == nil)
    }

    @Test func aLogoAlreadyStoredForTheNameIsUsedInPlaceOfANewOne() async throws {
        defer { app.remove() }
        try app.scene.write(try TestPicture.png(width: 200, height: 200), to: app.locations.logo(of: app.work))
        let file = app.scene.root.appendingPathComponent("net/mine.png")
        try app.scene.write(try TestPicture.png(width: 300, height: 300), to: file)
        await model.logoPicker.useFile(.success(file))
        await type("Work")
        #expect(model.storedLogo == app.locations.logo(of: app.work) && model.request?.newLogo == nil)
        _ = try #require(await model.add())
    }
}
