import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct RemovalTests {
    let app: AppScene
    let data: URL

    init() throws {
        app = try AppScene()
        data = app.locations.data(of: app.work)
    }

    private func profileRemoval() throws -> RemovalModel {
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        return RemovalModel.ofProfile(app.work, core: app.core)
    }

    private func uninstall() throws -> RemovalModel {
        try app.scene.makeEverythingAsTheBashScriptsDid()
        return RemovalModel.ofEverything(core: app.core)
    }

    private func lines(under title: String, in model: RemovalModel) -> [String] {
        model.groups.first { $0.title == title }?.lines ?? []
    }

    @Test func nothingCanBeRemovedBeforeThePlanIsMade() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        #expect(model.plan == nil && !model.canRemove && model.groups.isEmpty)
        await model.remove()
        await model.removeAfterTheUserConfirmedDeletingTheData()
        #expect(!model.isDone && app.scene.exists(app.locations.launcher(of: app.work)))
    }

    @Test func thePlanListsWhatGoesAndThatTheDataIsKept() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load()
        #expect(model.title == "Remove Brave Work?" && model.canRemove && !model.deletesData && model.hasDataToDelete)
        #expect(model.groups.map(\.title) == [RemovalList.trashed, RemovalList.kept])
        let trashed = lines(under: RemovalList.trashed, in: model)
        #expect(trashed.contains(PlainText.path(app.locations.launcher(of: app.work))))
        #expect(trashed.contains(PlainText.path(app.locations.appCopy(of: app.work))))
        #expect(!trashed.contains(PlainText.path(data)))
        #expect(lines(under: RemovalList.kept, in: model)
            == ["Profile data of Work: \(PlainText.path(data))", RemovalList.regularBrave])
    }

    @Test func removingKeepsTheDataByDefault() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load()
        await model.remove()
        #expect(model.isDone && !model.isAskingToDeleteData && !model.canRemove)
        #expect(!app.scene.exists(app.locations.launcher(of: app.work)) && app.scene.bookmarksAreKept(of: "Work"))
        #expect(model.summary.first == "Done.")
        #expect(model.summary.last == "The profile data is kept: \(PlainText.path(data))")
    }

    @Test func aPlanThatDeletesDataListsTheDataWithItsSize() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load(deletingData: true)
        #expect(model.deletesData)
        let deleted = lines(under: RemovalList.deletedData, in: model)
        #expect(deleted.count == 1 && deleted.first?.hasPrefix("Work, ") == true)
        #expect(deleted.first?.hasSuffix(": \(PlainText.path(data))") == true)
        #expect(lines(under: RemovalList.kept, in: model) == [RemovalList.regularBrave])
        await model.load(deletingData: false)
        #expect(!model.deletesData && lines(under: RemovalList.deletedData, in: model).isEmpty)
    }

    @Test func removeAloneNeverDeletesDataItAsksFirst() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load(deletingData: true)
        await model.remove()
        #expect(model.isAskingToDeleteData && !model.isDone)
        #expect(app.scene.bookmarksAreKept(of: "Work") && app.scene.exists(app.locations.launcher(of: app.work)))
        #expect(app.scene.namesInTrash(startingWith: "").isEmpty)
    }

    @Test func dataIsDeletedOnlyAfterTheUserConfirmedIt() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load(deletingData: true)
        await model.remove()
        await model.removeAfterTheUserConfirmedDeletingTheData()
        #expect(model.isDone && !app.scene.exists(data) && model.activity.problem == nil)
        #expect(app.scene.text(of: app.scene.trash.appendingPathComponent("Work/Default/Bookmarks")) == "bookmarks of Work\n")
    }

    @Test func theConfirmedPathDoesNothingForAPlanThatKeepsData() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load()
        await model.removeAfterTheUserConfirmedDeletingTheData()
        #expect(!model.isDone && app.scene.exists(app.locations.launcher(of: app.work)))
        #expect(app.scene.bookmarksAreKept(of: "Work"))
    }

    @Test func aRunningProfileStopsTheRemovalAndSaysWhy() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.load()
        #expect(!model.canRemove)
        #expect(lines(under: RemovalList.stops, in: model) == ["Brave Work is running. Quit it first."])
        await model.remove()
        #expect(!model.isDone && app.scene.exists(app.locations.launcher(of: app.work)))
    }

    @Test func aProfileOpenedAfterThePlanWasMadeIsLeftAloneAndReported() async throws {
        defer { app.remove() }
        let model = try profileRemoval()
        await model.load()
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.remove()
        #expect(!model.isDone && model.activity.problem == "Brave Work is running. Quit it first. Nothing was changed.")
        #expect(app.scene.exists(app.locations.launcher(of: app.work)))
    }

    @Test func aProfileThatDoesNotExistIsReported() async {
        defer { app.remove() }
        let model = RemovalModel.ofProfile(app.work, core: app.core)
        await model.load()
        #expect(model.plan == nil && model.activity.problem == "No profile named \"Work\" was found.")
    }

    @Test func uninstallingEverythingKeepsTheDataAndWhatIsNotOurs() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.load()
        #expect(model.title == "Uninstall everything?" && model.canRemove)
        #expect(lines(under: RemovalList.deletedForGood, in: model).contains(PlainText.path(app.locations.routerApp)))
        #expect(lines(under: RemovalList.leftAlone, in: model).contains { $0.hasPrefix(PlainText.path(app.scene.unknownFile)) })
        await model.remove()
        #expect(model.isDone && model.summary.first == "Done.")
        #expect(app.scene.everythingOfOursIsGone && app.scene.strangersAreKept)
        #expect(app.scene.bookmarksAreKept(of: "Work") && app.scene.bookmarksAreKept(of: "Client A"))
    }

    @Test func uninstallingStopsWhileTheRouterIsTheDefaultBrowser() async throws {
        defer { app.remove() }
        let model = try uninstall()
        app.scene.system.appsOpeningWebLinks = ["http": app.locations.routerApp, "https": app.locations.routerApp]
        await model.load()
        #expect(!model.canRemove)
        #expect(lines(under: RemovalList.stops, in: model) == [StopReason.routerIsDefaultBrowser.sentence])
    }

    @Test func uninstallingNeedsTheUsersWordWhenMacOSDoesNotNameTheDefaultBrowser() async throws {
        defer { app.remove() }
        let model = try uninstall()
        await model.load()
        #expect(model.plan?.needsWordThatAnotherBrowserIsTheDefault == true && !model.canRemove)
        await model.remove()
        #expect(!model.isDone && app.scene.exists(app.locations.routerApp))
        model.userSaysAnotherBrowserIsTheDefault = true
        #expect(model.canRemove)
        await model.remove()
        #expect(model.isDone && app.scene.everythingOfOursIsGone && app.scene.bookmarksAreKept(of: "Work"))
    }

    @Test func uninstallingDeletesAllDataOnlyThroughTheConfirmedPath() async throws {
        defer { app.remove() }
        let model = try uninstall()
        try app.makeAnotherBrowserTheDefault()
        await model.load(deletingData: true)
        #expect(lines(under: RemovalList.deletedData, in: model).count == 2)
        await model.remove()
        #expect(model.isAskingToDeleteData && app.scene.bookmarksAreKept(of: "Work") && !app.scene.everythingOfOursIsGone)
        await model.removeAfterTheUserConfirmedDeletingTheData()
        #expect(model.isDone && !app.scene.exists(app.locations.profileData) && app.scene.strangersAreKept)
    }

    @Test func itemsThatCouldNotBeRemovedAreNamedInTheSummary() throws {
        defer { app.remove() }
        let stuck = app.locations.base.appendingPathComponent("icons")
        let result = RemovalResult(removed: [RemovedItem(place: stuck, outcome: .notRemoved),
                                             RemovedItem(place: data, outcome: .movedToTrash(data))],
                                   notDeleted: [app.locations.updateAgent], reasonTheRouterStays: "it did not quit.")
        #expect(RemovalList.summary(of: result, after: nil) == [
            "3 item(s) could not be removed.",
            "Could not delete: \(PlainText.path(app.locations.updateAgent))",
            "The link router could not be removed: it did not quit.",
            "Could not remove: \(PlainText.path(stuck))",
            "1 item(s) went to the Trash. Empty the Trash to free the disk space.",
        ])
    }
}
