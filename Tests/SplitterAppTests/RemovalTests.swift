import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct RemovalTests {
    let app: AppScene
    let data: URL
    let launcher: URL

    init() throws {
        app = try AppScene()
        data = app.locations.data(of: app.work)
        launcher = app.locations.launcher(of: app.work)
    }

    private func profileRemoval() throws -> RemovalModel {
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        return RemovalModel(of: .profile(app.work, .brave), services: app.services, longWork: app.longWork)
    }

    private func uninstall() throws -> RemovalModel {
        try app.scene.makeEverythingAsTheBashScriptsDid()
        return RemovalModel(of: .everything, services: app.services, longWork: app.longWork)
    }

    private func lines(under title: String, in model: RemovalModel) -> [String] {
        model.groups.first { $0.title == title }?.lines ?? []
    }

    private var nothingWasRemoved: Bool {
        app.scene.exists(launcher) && app.scene.bookmarksAreKept(of: "Work")
            && app.scene.namesInTrash(startingWith: "").isEmpty
    }

    @Test func nothingCanBeRemovedBeforeThePlanIsShown() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        #expect(model.plan == nil && !model.canRemove && model.groups.isEmpty)
        model.typedWord = "delete"
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
    }

    @Test func thePlanListsWhatGoesAndThatTheDataIsKept() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan()
        #expect(model.title == "Remove Brave Work?" && model.buttonTitle == "Remove")
        #expect(model.canRemove && !model.wantsToDeleteData && model.hasDataToDelete)
        #expect(model.groups.map(\.title) == [RemovalText.trashed, RemovalText.kept])
        let trashed = lines(under: RemovalText.trashed, in: model)
        #expect(trashed.contains(PlainText.path(launcher)))
        #expect(trashed.contains(PlainText.path(app.locations.appCopy(of: app.work))))
        #expect(!trashed.contains(PlainText.path(data)))
        #expect(lines(under: RemovalText.kept, in: model)
            == ["Profile data of Work: \(PlainText.path(data))", RemovalText.regularBrave])
    }

    @Test func removingKeepsTheDataByDefault() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan()
        await model.remove()
        #expect(model.isDone && !model.canRemove && !app.longWork.isRunning)
        #expect(!app.scene.exists(launcher) && app.scene.bookmarksAreKept(of: "Work"))
        #expect(model.summary == ["Done.", "6 items went to the Trash. Empty the Trash to free the disk space.",
                                  "The profile data is kept: \(PlainText.path(data))"])
        #expect(model.title == "Brave Work was removed")
    }

    @Test func theTitleSaysHowTheWorkEnded() {
        defer { app.remove() }
        let clean = RemovalResult(removed: [], notDeleted: [], reasonTheRouterStays: nil)
        let troubled = RemovalResult(removed: [], notDeleted: [launcher], reasonTheRouterStays: nil)
        #expect(RemovalText.title(for: .profile(app.work, .brave), after: troubled) == "Brave Work was not removed completely")
        #expect(RemovalText.title(for: .everything, after: clean) == "Everything was uninstalled")
        #expect(RemovalText.title(for: .everything, after: troubled) == "Not everything was uninstalled")
    }

    @Test func aSheetLeftOpenSeesThatTheProfileHasQuit() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.showPlan(deletingData: true)
        model.typedWord = "delete"
        #expect(model.isStopped && !model.canRemove)
        await model.lookAgainWhileStopped()
        #expect(model.isStopped && model.typedWord == "delete")
        app.scene.apps.running = []
        await model.lookAgainWhileStopped()
        #expect(!model.isStopped && lines(under: RemovalText.stops, in: model).isEmpty)
        #expect(model.typedWord.isEmpty && model.plan?.deletesData == true && !model.canRemove && nothingWasRemoved)
        await model.lookAgainWhileStopped()
        model.typedWord = "delete"
        #expect(model.canRemove)
    }

    @Test func aTypedWordNeverDeletesDataThatThePlanKeeps() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan()
        model.typedWord = "delete"
        await model.remove()
        #expect(model.isDone && app.scene.bookmarksAreKept(of: "Work"))
    }

    @Test func aPlanThatDeletesDataListsTheDataWithItsSize() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        #expect(model.wantsToDeleteData && model.plan?.deletesData == true)
        #expect(model.buttonTitle == "Remove and Delete Data")
        let deleted = lines(under: RemovalText.deletedData, in: model)
        #expect(deleted.count == 1 && deleted.first?.hasPrefix("Work, ") == true)
        #expect(deleted.first?.hasSuffix(": \(PlainText.path(data))") == true)
        #expect(lines(under: RemovalText.kept, in: model) == [RemovalText.regularBrave])
    }

    @Test func dataIsNotDeletedWithoutTheTypedWord() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        #expect(!model.canRemove)
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved && model.activity.problem == RemovalModel.needsTheWord)
    }

    @Test(arguments: ["Delete", "delete ", "yes", "DELETE", "delet"])
    func dataIsNotDeletedWithAnotherWord(_ word: String) async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        model.typedWord = word
        #expect(!model.canRemove)
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved && model.activity.problem == RemovalModel.needsTheWord)
    }

    @Test func dataIsDeletedAfterTheWordWasTypedForThePlanShown() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        model.typedWord = "delete"
        #expect(model.canRemove)
        await model.remove()
        #expect(model.isDone && !app.scene.exists(data) && model.activity.problem == nil)
        #expect(app.scene.text(of: app.scene.trash.appendingPathComponent("Work/Default/Bookmarks")) == "bookmarks of Work\n")
    }

    @Test func aNewPlanForgetsTheTypedWord() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        model.typedWord = "delete"
        await model.showPlan(deletingData: false)
        #expect(model.typedWord.isEmpty && !model.wantsToDeleteData)
        #expect(lines(under: RemovalText.deletedData, in: model).isEmpty)
        await model.showPlan(deletingData: true)
        #expect(model.typedWord.isEmpty && !model.canRemove)
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
    }

    @Test func aListThatChangedSinceItWasShownIsShownAgainAndNeedsTheWordAgain() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan(deletingData: true)
        model.typedWord = "delete"
        let stored = app.locations.logo(of: app.work)
        try FileManager.default.removeItem(at: stored)
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved && model.activity.problem == RemovalModel.listChanged)
        #expect(model.typedWord.isEmpty && !model.canRemove)
        #expect(!lines(under: RemovalText.trashed, in: model).contains(PlainText.path(stored)))
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
        model.typedWord = "delete"
        await model.remove()
        #expect(model.isDone && !app.scene.exists(data))
    }

    @Test func switchingDataDeletionWhileAPlanIsMadeShowsOnlyTheLastChoice() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let held = HeldCall()
        app.beforeProfiles = held.waitIfFirst
        let model = RemovalModel(of: .profile(app.work, .brave), services: app.services, longWork: app.longWork)
        let slowPlan = Task { await model.showPlan(deletingData: false) }
        await held.isHeld.wait()
        #expect(model.plan == nil && !model.canRemove)
        await model.showPlan(deletingData: true)
        #expect(model.wantsToDeleteData && model.plan?.deletesData == true)
        held.release()
        await slowPlan.value
        #expect(model.wantsToDeleteData && model.plan?.deletesData == true && !model.canRemove)
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
    }

    @Test func aRunningProfileStopsTheRemovalAndSaysWhy() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.showPlan()
        #expect(!model.canRemove)
        #expect(lines(under: RemovalText.stops, in: model) == ["Brave Work is running. Quit it first."])
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
    }

    @Test func aProfileOpenedAfterThePlanWasShownIsLeftAlone() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan()
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved && model.activity.problem == RemovalModel.listChanged)
        #expect(lines(under: RemovalText.stops, in: model) == ["Brave Work is running. Quit it first."])
    }

    @Test func nothingIsRemovedWhileOtherLongWorkRuns() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.showPlan()
        #expect(app.longWork.begin("Updating Brave"))
        await model.remove()
        #expect(!model.isDone && nothingWasRemoved)
        #expect(model.activity.problem == "Updating Brave is still running. Wait until it has finished.")
    }

    @Test func aProfileThatDoesNotExistIsReported() async {
        defer { app.remove() }
        let model = RemovalModel(of: .profile(app.work, .brave), services: app.services, longWork: app.longWork)
        await model.showPlan()
        #expect(model.plan == nil && model.activity.problem == "No profile named \"Work\" was found.")
    }

    @Test func uninstallingEverythingKeepsTheDataAndWhatIsNotOurs() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.showPlan()
        #expect(model.title == "Uninstall everything?" && model.buttonTitle == "Uninstall" && model.canRemove)
        #expect(lines(under: RemovalText.deletedForGood, in: model).contains(PlainText.path(app.locations.routerApp)))
        #expect(lines(under: RemovalText.leftAlone, in: model).contains { $0.hasPrefix(PlainText.path(app.scene.unknownFile)) })
        await model.remove()
        #expect(model.isDone && model.summary.first == "Done.")
        #expect(model.summary.contains { $0.hasSuffix("items were deleted for good.") })
        #expect(app.scene.everythingOfOursIsGone && app.scene.strangersAreKept)
        #expect(app.scene.bookmarksAreKept(of: "Work") && app.scene.bookmarksAreKept(of: "Client A"))
        #expect(model.title == "Everything was uninstalled")
    }

    @Test func uninstallingKeepsTheLinkSettingsWithTheDataAndSaysSo() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.showPlan()
        let settings = "\(RemovalText.linkSettings): \(PlainText.path(app.locations.router))"
        #expect(lines(under: RemovalText.kept, in: model).contains(settings) && model.offersToDeleteData)
        #expect(!lines(under: RemovalText.trashed, in: model).contains(PlainText.path(app.locations.router)))
        await model.remove()
        let stored = RouterSettings(folder: app.locations.router)
        #expect(model.isDone && stored.profileOrder.map(\.text) == ["Work"] && stored.switcherSeconds == 1.5)
    }

    @Test func uninstallingWithTheDataAlsoRemovesTheLinkSettings() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.showPlan(deletingData: true)
        #expect(lines(under: RemovalText.trashed, in: model).contains(PlainText.path(app.locations.router)))
        #expect(!lines(under: RemovalText.kept, in: model).contains { $0.hasPrefix(RemovalText.linkSettings) })
        model.typedWord = "delete"
        await model.remove()
        #expect(model.isDone && !app.scene.exists(app.locations.router) && !app.scene.exists(app.locations.profileData))
    }

    @Test func uninstallingStopsWhileTheRouterIsTheDefaultBrowser() async throws {
        defer { app.remove() }
        let model = try uninstall()
        app.scene.system.appsOpeningWebLinks = ["http": app.locations.routerApp, "https": app.locations.routerApp]
        await model.showPlan()
        #expect(!model.canRemove)
        #expect(lines(under: RemovalText.stops, in: model) == [StopReason.routerIsDefaultBrowser.sentence])
    }

    @Test func uninstallingNeedsTheUsersWordWhenMacOSDoesNotNameTheDefaultBrowser() async throws {
        defer { app.remove() }
        let model = try uninstall()
        await model.showPlan()
        #expect(model.plan?.needsWordThatAnotherBrowserIsTheDefault == true && !model.canRemove)
        await model.remove()
        #expect(!model.isDone && app.scene.exists(app.locations.routerApp))
        model.userSaysAnotherBrowserIsTheDefault = true
        #expect(model.canRemove)
        await model.remove()
        #expect(model.isDone && app.scene.everythingOfOursIsGone && app.scene.bookmarksAreKept(of: "Work"))
    }

    @Test func uninstallingDeletesAllDataOnlyAfterTheTypedWord() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.showPlan(deletingData: true)
        #expect(model.buttonTitle == "Uninstall and Delete Data")
        #expect(lines(under: RemovalText.deletedData, in: model).count == 2)
        await model.remove()
        #expect(!model.isDone && app.scene.bookmarksAreKept(of: "Work") && !app.scene.everythingOfOursIsGone)
        model.typedWord = "delete"
        await model.remove()
        #expect(model.isDone && !app.scene.exists(app.locations.profileData) && app.scene.strangersAreKept)
    }

    @Test func theSummaryCountsTheTrashAndWhatWasDeletedForGoodApart() throws {
        defer { app.remove() }
        let stuck = app.locations.base.appendingPathComponent("icons")
        let result = RemovalResult(removed: [RemovedItem(place: stuck, outcome: .notRemoved),
                                             RemovedItem(place: data, outcome: .movedToTrash(data)),
                                             RemovedItem(place: launcher, outcome: .deletedForGood)],
                                   notDeleted: [app.locations.updateAgent], reasonTheRouterStays: "it did not quit.")
        #expect(RemovalText.summary(of: result, after: nil) == [
            "3 items could not be removed.",
            "Could not delete: \(PlainText.path(app.locations.updateAgent))",
            "The link router could not be removed: it did not quit.",
            "Could not remove: \(PlainText.path(stuck))",
            "1 item went to the Trash. Empty the Trash to free the disk space.",
            "1 item was deleted for good.",
        ])
        let nothing = RemovalResult(removed: [RemovedItem(place: stuck, outcome: .alreadyGone)], notDeleted: [],
                                    reasonTheRouterStays: nil)
        #expect(RemovalText.summary(of: nothing, after: nil) == ["Done."])
        let one = RemovalResult(removed: [RemovedItem(place: stuck, outcome: .changedSinceListed)], notDeleted: [],
                                reasonTheRouterStays: nil)
        #expect(RemovalText.summary(of: one, after: nil).first == "1 item could not be removed.")
    }
}
