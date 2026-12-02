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
        model = ProfilesModel(services: app.services, longWork: app.longWork)
    }

    @Test func anEmptyMacListsNothingAndSaysItHasLooked() async {
        defer { app.remove() }
        #expect(!model.hasLoaded)
        await model.refresh()
        #expect(model.items.isEmpty && model.hasLoaded && !model.hasProfile && model.activity.problem == nil)
    }

    @Test func eachProfileIsListedWithTheShortBraveVersionAndWhetherItRuns() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeProfileAsTheBashInstallerDid("Client A")
        app.scene.apps.running = [app.locations.appCopy(of: app.work)]
        await model.refresh()
        #expect(model.items.map(\.title) == ["Brave Client A", "Brave Work"])
        #expect(model.items.map(\.detail) == ["Brave 1.100.59", "Brave 1.100.59"])
        #expect(model.items.map(\.fullVersion) == ["App version 158.1.100.59", "App version 158.1.100.59"])
        #expect(model.items.map(\.isRunning) == [false, true])
        #expect(model.items.allSatisfy { $0.canOpen && $0.canChangeIcon && !$0.hasOnlyItsData } && model.hasProfile)
        #expect(model.item(named: "Nobody") == nil)
    }

    @Test func iconsAreReadOnceWhenTheListIsRead() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeProfileAsTheBashInstallerDid("Client A")
        try app.scene.write(try TestPicture.png(width: 64, height: 64), to: app.locations.icon(of: app.work))
        await model.refresh()
        #expect(Array(model.icons.keys) == ["Work"] && model.icons["Work"]?.size.width == 64)
    }

    @Test func aProfileWithMissingPartsSaysWhichAndCannotBeOpened() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: app.locations.launcher(of: app.work))
        await model.refresh()
        let item = try #require(model.items.first)
        #expect(item.detail == "Incomplete. Missing: the launcher." && item.fullVersion == nil)
        #expect(!item.canOpen && !item.canChangeIcon && !item.hasOnlyItsData)
        await model.open(item)
        model.startChangingIcon(of: item)
        #expect(app.scene.apps.broughtToFront.isEmpty && model.iconEdit == nil)
    }

    @Test func dataKeptAfterARemovalIsListedAsDataOnly() async throws {
        defer { app.remove() }
        try app.scene.write("bookmarks\n", to: app.scene.bookmarks(of: app.work))
        await model.refresh()
        let item = try #require(model.items.first)
        #expect(item.hasOnlyItsData && !item.canOpen && !item.canChangeIcon && !model.hasProfile && item.title == "Work")
        #expect(item.detail == "Only its data is kept. Add a profile with this name to use it again.")
    }

    @Test func aProfileWithoutAReadableVersionSaysSo() {
        let summary = ProfileSummary(name: app.work, browser: .brave, appVersion: nil, isRunning: false, missingParts: [])
        #expect(ProfileItem(summary: summary).detail == "Brave version unknown")
        app.remove()
    }

    @Test func openingAProfileOpensItsLauncher() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.open(try app.item(named: "Work"))
        #expect(app.scene.apps.broughtToFront == [app.locations.launcher(of: app.work)])
        #expect(model.activity.problem == nil && model.items.count == 1 && !app.longWork.isRunning)
    }

    @Test func aProfileThatCannotBeOpenedIsReportedInTheWindow() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.refusesToOpen = true
        await model.open(try app.item(named: "Work"))
        #expect(model.activity.problem != nil && !model.activity.isBusy)
        model.activity.dismissProblem()
        #expect(model.activity.problem == nil)
    }

    @Test func aListThatCannotBeReadIsReportedInTheWindow() async {
        defer { app.remove() }
        app.scene.userID = 0
        await model.refresh()
        #expect(model.activity.problem == "This must not run as root." && model.hasLoaded)
    }

    @Test func theSheetsStartFromTheSelectedProfile() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(model.selected == nil)
        model.selection = "Work"
        let selected = try #require(model.selected)
        model.startChangingIcon(of: selected)
        model.startRemoving(selected)
        model.startAdding()
        #expect(model.iconEdit?.profile == app.work && model.removal?.subject == .profile(app.work, .brave))
        #expect(model.newProfile != nil)
    }

    @Test func anAddedProfileIsListedSelectedAndExplained() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        let added = try app.scene.profiles.add(NewProfile(name: app.work, colour: NewProfileModel.usualColour),
                                               launcher: app.scene.launcherProgram)
        await model.profileWasAdded(added, usingKeptData: false)
        #expect(model.selection == "Work" && model.items.map(\.title) == ["Brave Work"])
        #expect(model.notice
            == "Brave Work is set up. In the new Brave window, open Settings, then Sync, and join your sync chain.")
        model.startRemoving(try #require(model.selected))
        #expect(model.notice == nil)
    }

    @Test func theNoticeAfterAddingNamesWhatWentWrong() throws {
        defer { app.remove() }
        let troubled = AddedProfile(name: app.work, browser: .brave, launcher: app.locations.launcher(of: app.work),
                                    dataFolder: app.locations.data(of: app.work), label: IconLabel(startOf: app.work),
                                    reasonTheIconWasNotMade: "the picture was refused.", wasOpened: false)
        #expect(ProfilesModel.notice(after: troubled, usingKeptData: true)
            == "Brave Work is set up. Its icon could not be made, so it has Brave's own icon: the picture was refused. "
            + "It could not be opened from here. Open it yourself. It uses the data that was still there.")
    }
}
