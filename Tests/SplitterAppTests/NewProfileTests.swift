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
        model = NewProfileModel(services: app.services, longWork: app.longWork)
        try app.scene.makeMaster()
    }

    private func type(_ name: String, into model: NewProfileModel? = nil) async {
        let model = model ?? self.model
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

    @Test func chromeIsOfferedOnlyWhenItIsInstalledAndAChromeProfileIsAddedAsChrome() async throws {
        defer { app.remove() }
        await model.lookForBrowsers()
        #expect(model.browsers == [.brave] && model.browser == .brave)
        try app.scene.makeInstalledChrome()
        await model.lookForBrowsers()
        #expect(model.browsers == [.brave, .chrome])
        model.browser = .chrome
        await type("Work")
        #expect(model.request?.browser == .chrome)
        let added = try #require(await model.add())
        #expect(added.browser == .chrome && added.launcher == app.locations.launcher(of: app.work, browser: .chrome))
        #expect(ProfilesModel.notice(after: added, usingKeptData: false) == "Chrome Work is set up.")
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
        #expect(model.nameProblem
            == "A profile named \"Work\" already exists. Choose another name, or remove that profile first.")
        #expect(!model.canAdd)
        await type("Personal")
        #expect(model.nameProblem == nil && model.canAdd)
    }

    @Test func aNameTypedWhileTheLastOneIsStillCheckedWins() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let held = HeldCall()
        app.beforeProfiles = held.waitIfFirst
        let model = NewProfileModel(services: app.services, longWork: app.longWork)
        model.name = "Work"
        let slowCheck = Task { await model.checkName() }
        await held.isHeld.wait()
        await type("Personal", into: model)
        #expect(model.checkedName == "Personal" && model.nameProblem == nil && model.canAdd)
        held.release()
        await slowCheck.value
        #expect(model.checkedName == "Personal" && model.nameProblem == nil && model.canAdd)
        #expect(model.request?.name.text == "Personal")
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
        let item = try app.item(named: "Work")
        #expect(item.summary.isComplete && item.summary.colour?.text == "#22AA44" && item.summary.label?.text == "Work")
        #expect(model.activity.problem == nil && !model.activity.isBusy && !app.longWork.isRunning)
    }

    @Test func aFailedAddIsShownAndLeavesNothingBehind() async throws {
        defer { app.remove() }
        try FileManager.default.removeItem(at: app.locations.master)
        await type("Work")
        #expect(await model.add() == nil)
        #expect(model.activity.problem?.hasPrefix("No Brave app passed its signature check.") == true)
        #expect(try app.scene.profiles.list().isEmpty)
    }

    @Test func nothingIsAddedWhileOtherLongWorkRuns() async throws {
        defer { app.remove() }
        await type("Work")
        #expect(app.longWork.begin("Updating Brave"))
        #expect(await model.add() == nil)
        #expect(model.activity.problem == "Updating Brave is still running. Wait until it has finished.")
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
        #expect(try app.item(named: "Work").summary.isComplete)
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
        #expect(model.logoPicker.logo?.note.hasPrefix("300 x 300 pixels") == true && model.logoPicker.search.problem == nil)
        _ = try #require(await model.add())
        #expect(try app.item(named: "Work").summary.hasLogo)
    }

    @Test func aLogoThatCannotBeUsedSaysWhyAndIsNotGiven() async throws {
        defer { app.remove() }
        let picker = model.logoPicker
        let file = app.scene.root.appendingPathComponent("net/not-a-picture.png")
        try app.scene.write("text", to: file)
        await picker.useFile(.success(file))
        #expect(picker.logo == nil)
        #expect(picker.search.problem?.hasPrefix("That cannot be used. That file is not an SVG picture or a PNG picture") == true)
        picker.website = "  example.com "
        #expect(picker.canSearchWebsite)
        await picker.searchWebsite()
        #expect(picker.logo == nil && picker.search.problem?.hasPrefix("That cannot be used. ") == true)
        #expect(app.scene.unreachableSites.asked.first == "https://example.com/")
        picker.forget()
        #expect(picker.search.problem == nil)
        await picker.useFile(.failure(CocoaError(.fileReadNoPermission)))
        #expect(picker.search.problem?.hasPrefix("That cannot be used. ") == true)
    }

    @Test func aLogoSearchCanBeStoppedAndThenSaysNothing() async throws {
        defer { app.remove() }
        let site = SiteThatNeverAnswers()
        app.sites = site.fetcher
        let picker = LogoPickerModel(services: app.services)
        picker.website = "example.com"
        let search = Task { await picker.searchWebsite() }
        await site.wasAsked.wait()
        #expect(picker.search.isBusy && !picker.canSearchWebsite)
        picker.stopSearch()
        await search.value
        #expect(!picker.search.isBusy && picker.logo == nil && picker.search.problem == nil)
        #expect(picker.canSearchWebsite)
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
