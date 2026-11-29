import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct ProfileListTests {
    let app: AppScene
    let model: ProfilesModel

    init() throws {
        app = try AppScene()
        model = ProfilesModel(core: app.core)
    }

    @Test func anEmptyMacListsNothingAndSaysItHasLooked() async {
        defer { app.remove() }
        #expect(!model.hasLoaded)
        await model.refresh()
        #expect(model.rows.isEmpty && model.hasLoaded && model.activity.problem == nil)
    }

    @Test func eachProfileIsListedWithItsVersionAndWhetherItRuns() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeProfileAsTheBashInstallerDid("Client A")
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.refresh()
        #expect(model.rows.map(\.title) == ["Brave Client A", "Brave Work"])
        #expect(model.rows.map(\.detail) == ["Brave 158.1.100.59", "Brave 158.1.100.59"])
        #expect(model.rows.map(\.isRunning) == [false, true])
        #expect(model.rows.allSatisfy { $0.canOpen && $0.canChangeIcon && !$0.hasOnlyItsData })
        #expect(model.row(named: "Work")?.summary.icon == app.locations.icon(of: app.work))
        #expect(model.row(named: "Nobody") == nil)
    }

    @Test func aProfileWithMissingPartsSaysWhichAndCannotBeOpened() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: app.locations.launcher(of: app.work))
        await model.refresh()
        let row = try #require(model.rows.first)
        #expect(row.detail == "Incomplete. Missing: the launcher.")
        #expect(!row.canOpen && !row.canChangeIcon && !row.hasOnlyItsData)
    }

    @Test func dataKeptAfterARemovalIsListedAsDataOnly() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks\n", to: app.scene.bookmarks(of: app.work))
        await model.refresh()
        let row = try #require(model.rows.first)
        #expect(row.hasOnlyItsData && !row.canOpen && !row.canChangeIcon)
        #expect(row.detail == "Only its data is kept. Add a profile with this name to use it again.")
    }

    @Test func aProfileWithoutAReadableVersionSaysSo() {
        let summary = ProfileSummary(name: app.work, braveVersion: nil, isRunning: false, missingParts: [])
        #expect(ProfileRow(summary: summary).detail == "Brave version unknown")
        app.remove()
    }

    @Test func openingAProfileOpensItsLauncher() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.open(app.work)
        #expect(app.scene.apps.broughtToFront == [app.locations.launcher(of: app.work)])
        #expect(model.activity.problem == nil && model.rows.count == 1)
    }

    @Test func aProfileThatCannotBeOpenedIsReportedInTheWindow() async throws {
        defer { app.remove() }
        app.scene.apps.refusesToOpen = true
        await model.open(app.work)
        #expect(model.activity.problem != nil && !model.activity.isBusy)
    }

    @Test func aListThatCannotBeReadIsReportedInTheWindow() async {
        defer { app.remove() }
        app.scene.userID = 0
        await model.refresh()
        #expect(model.activity.problem == "This must not run as root." && model.hasLoaded)
    }

    @Test func theNoticeAfterAddingSaysWhatIsLeftToDo() throws {
        defer { app.remove() }
        let label = IconLabel(startOf: app.work)
        let added = AddedProfile(name: app.work, launcher: app.locations.launcher(of: app.work),
                                 dataFolder: app.locations.data(of: app.work), label: label,
                                 reasonTheIconWasNotMade: nil, wasOpened: true)
        #expect(ProfilesModel.notice(after: added, usingKeptData: false)
            == "Brave Work is set up. In the new Brave window, open Settings, then Sync, and join your sync chain.")
        let troubled = AddedProfile(name: app.work, launcher: added.launcher, dataFolder: added.dataFolder, label: label,
                                    reasonTheIconWasNotMade: "the picture was refused.", wasOpened: false)
        #expect(ProfilesModel.notice(after: troubled, usingKeptData: true)
            == "Brave Work is set up. Its icon could not be made, so it has Brave's own icon: the picture was refused. "
            + "It could not be opened from here. Open it yourself. It uses the data that was still there.")
    }
}
