import Combine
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

    private var copyOfWork: URL { app.locations.appCopy(of: app.work) }

    private func item(running: Bool, _ copyState: CopyState) -> ProfileItem {
        ProfileItem(summary: ProfileSummary(name: app.work, browser: .brave, appVersion: "158.1.100.59",
                                            isRunning: running, missingParts: [], copyState: copyState))
    }

    private func setChangeDate(_ date: Date, of file: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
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

    @Test func aPictureIsLoadedAgainOnlyWhenItsChangeDateMoved() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        let icon = app.locations.icon(of: app.work)
        let firstDate = Date(timeIntervalSince1970: 1_800_000_000)
        try app.scene.write(try TestPicture.png(width: 64, height: 64), to: icon)
        try setChangeDate(firstDate, of: icon)
        await model.refresh()
        try app.scene.write(try TestPicture.png(width: 32, height: 32), to: icon)
        try setChangeDate(firstDate, of: icon)
        await model.refresh()
        #expect(model.icons["Work"]?.size.width == 64)
        try setChangeDate(firstDate.addingTimeInterval(1), of: icon)
        await model.refresh()
        #expect(model.icons["Work"]?.size.width == 32)
        try FileManager.default.removeItem(at: icon)
        await model.refresh()
        #expect(model.icons.isEmpty)
    }

    @Test func aLookThatFindsNothingNewAssignsNothing() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.write(try TestPicture.png(width: 64, height: 64), to: app.locations.icon(of: app.work))
        await model.refresh()
        var changes = 0
        let watching = model.objectWillChange.sink { _ in changes += 1 }
        await model.refresh()
        #expect(changes == 0)
        app.scene.apps.running = [copyOfWork]
        await model.refresh()
        watching.cancel()
        #expect(changes == 1 && model.items.map(\.status) == [.running])
    }

    @Test func theStateOfARowIsTheFirstLineThatApplies() {
        defer { app.remove() }
        let ready = CopyState.updateReady(version: ProfileScene.masterVersion)
        #expect(item(running: true, .beingReplaced).status?.text == "Updating…")
        #expect(item(running: false, .beingReplaced).status?.text == "Updating…")
        #expect(item(running: true, ready).status?.text == "Running. Restart to update.")
        #expect(item(running: true, .current).status?.text == "Running")
        #expect(item(running: false, ready).status?.text == "Update ready")
        #expect(item(running: false, .current).status == nil)
    }

    @Test func onlyUpdateReadyHasHelpAndItNamesTheVersionOfTheNextStart() {
        defer { app.remove() }
        let ready = CopyState.updateReady(version: ProfileScene.masterVersion)
        #expect(item(running: false, ready).statusHelp == "It takes Brave 1.101.5 at its next start.")
        #expect(item(running: true, ready).statusHelp == nil && item(running: true, .current).statusHelp == nil)
        #expect(item(running: false, .beingReplaced).statusHelp == nil && item(running: false, .current).statusHelp == nil)
    }

    @Test func aRowGoesFromUpdateReadyToUpdatingToUpdatedAndRunningAsItsCopyIsReplaced() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(model.items.map(\.status) == [.updateReady] && model.items.map(\.wasJustUpdated) == [false])
        let incoming = app.locations.incomingCopy(of: app.work, madeByProcess: 4242)
        try app.scene.makeBrave(at: incoming, version: ProfileScene.masterVersion)
        app.scene.apps.aliveProcesses = [4242]
        await model.refresh()
        #expect(model.items.map(\.status) == [.updating] && model.items.map(\.wasJustUpdated) == [false])
        try FileManager.default.removeItem(at: copyOfWork)
        try FileManager.default.moveItem(at: incoming, to: copyOfWork)
        app.scene.apps.running = [copyOfWork]
        await model.refresh()
        #expect(model.items.map(\.status) == [.running] && model.items.map(\.wasJustUpdated) == [true])
        #expect(model.items.map(\.detail) == ["Brave 1.101.5"])
    }

    @Test func aProfileWhoseVersionRoseReadsUpdatedForOneMinute() async throws {
        defer { app.remove() }
        var time = app.scene.now
        let model = ProfilesModel(services: app.services, longWork: app.longWork, now: { time })
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        await model.refresh()
        #expect(model.items.map(\.wasJustUpdated) == [false])
        try app.scene.makeBrave(at: copyOfWork, version: ProfileScene.masterVersion)
        await model.refresh()
        #expect(model.items.map(\.wasJustUpdated) == [true] && model.items.map(\.status) == [nil])
        time += ProfilesModel.timeUpdatedShows - 1
        await model.refresh()
        #expect(model.items.map(\.wasJustUpdated) == [true])
        time += 1
        await model.refresh()
        #expect(model.items.map(\.wasJustUpdated) == [false])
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

    @Test func aProfileWhoseCopyLostItsIconSaysSoUntilTheIconIsBack() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.refresh()
        #expect(model.items.map(\.warnings) == [["Its icon is missing."]])
        try app.scene.icons.giveIcon(to: copyOfWork)
        await model.refresh()
        #expect(model.items.map(\.warnings) == [[]])
    }

    @Test func anIconCanBeRestoredWhenAPictureIsStoredAndTheCopyIsThere() async throws {
        defer { app.remove() }
        for name in ["Client A", "Personal", "Work"] { try app.scene.makeProfileAsTheBashInstallerDid(name) }
        try FileManager.default.removeItem(at: app.locations.appCopy(of: try app.scene.name("Client A")))
        try FileManager.default.removeItem(at: app.locations.icon(of: try app.scene.name("Personal")))
        try app.scene.icons.giveIcon(to: copyOfWork)
        await model.refresh()
        #expect(model.items.map(\.title) == ["Brave Client A", "Brave Personal", "Brave Work"])
        #expect(model.items.map(\.canRestoreIcon) == [false, false, true])
        #expect(model.items.map(\.canRepair) == [false, false, true])
        await model.repair(try #require(model.item(named: "Personal")))
        #expect(app.scene.icons.calls.isEmpty && model.notice == nil && model.activity.problem == nil)
    }

    @Test func repairingAClosedProfileSetsItsIconAgainAndSaysSo() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        await model.repair(try app.item(named: "Work"))
        #expect(app.scene.icons.calls.count == 1 && app.scene.icons.hasIcon(copyOfWork))
        #expect(model.notice == "The icon of Brave Work was set again.")
        #expect(model.items.map(\.warnings) == [[]] && model.activity.problem == nil && !app.longWork.isRunning)
    }

    @Test func theLostIconOfARunningProfileIsNotRestoredAndTheRowSaysWhatToDo() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.running = [copyOfWork]
        let item = try app.item(named: "Work")
        #expect(!item.canRestoreIcon && !item.canRepair)
        #expect(item.warnings == ["Its icon is missing. Quit it and open it again to get it back."])
        await model.repair(item)
        #expect(app.scene.icons.calls.isEmpty && model.notice == nil && model.activity.problem == nil)
    }

    @Test func repairingQuitsABrowserWithoutTheLauncherAndSetsTheLostIconAgain() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.inUseByOtherProcesses = [copyOfWork]
        let item = try app.item(named: "Work")
        #expect(item.warnings == ["Brave was started from its app copy without the launcher. It uses other data.",
                                  "Its icon is missing."])
        #expect(!item.isRunning && item.status == nil && item.repairFixesAWarning)
        await model.repair(item)
        #expect(app.scene.apps.askedToQuitOtherData == [copyOfWork] && app.scene.apps.askedToQuit.isEmpty)
        #expect(app.scene.icons.hasIcon(copyOfWork) && model.items.map(\.warnings) == [[]])
        #expect(model.notice == "The Brave without the launcher was quit. The icon of Brave Work was set again.")
    }

    @Test func aBrowserWithoutTheLauncherThatDoesNotQuitIsReportedAndNothingElseIsRepaired() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.inUseByOtherProcesses = [copyOfWork]
        app.scene.apps.refusesToQuit = true
        await model.repair(try app.item(named: "Work"))
        #expect(model.activity.problem?.contains("did not quit") == true && model.notice == nil)
        #expect(app.scene.icons.calls.isEmpty)
    }

    @Test func repairingARunningProfileQuitsOnlyTheBrowserWithoutTheLauncher() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.running = [copyOfWork]
        app.scene.apps.inUseByOtherProcesses = [copyOfWork]
        await model.repair(try app.item(named: "Work"))
        #expect(app.scene.apps.running == [copyOfWork] && app.scene.apps.inUseByOtherProcesses.isEmpty)
        #expect(app.scene.icons.calls.isEmpty && model.notice == "The Brave without the launcher was quit.")
    }

    @Test func aClosedProfileWithAnUpdateIsUpdatedWithoutOpeningIt() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work", version: "158.1.100.59")
        try app.scene.makeMaster()
        app.scene.apps.inUseByOtherProcesses = [copyOfWork]
        let item = try app.item(named: "Work")
        #expect(item.canUpdate && !item.needsRestart)
        #expect(item.updateHelp == "Update Brave Work without opening it. This also quits the Brave without the launcher")
        await model.update(item)
        #expect(model.activity.problem == nil && model.notice == "The Brave without the launcher was quit. Brave Work was updated.")
        #expect(model.items.map(\.summary.appVersion) == [ProfileScene.masterVersion])
        #expect(model.items.map(\.canUpdate) == [false] && app.scene.apps.broughtToFront.isEmpty)
    }

    @Test func aRunningProfileThatNeedsItIsQuitAndOpenedAgain() async throws {
        defer { app.remove() }
        #expect(item(running: true, .updateReady(version: "2.0")).needsRestart)
        #expect(!item(running: true, .current).needsRestart && !item(running: true, .beingReplaced).needsRestart)
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.running = [copyOfWork]
        await model.restart(try app.item(named: "Work"))
        #expect(app.scene.apps.askedToQuit == [copyOfWork])
        #expect(app.scene.apps.broughtToFront == [app.locations.launcher(of: app.work)])
        app.scene.apps.running = [copyOfWork]
        app.scene.apps.refusesToQuit = true
        await model.restart(try app.item(named: "Work"))
        #expect(app.scene.apps.broughtToFront.count == 1 && model.activity.problem?.contains("did not quit") == true)
        #expect(app.scene.log.contains("Restarting \"Work\"") && app.scene.log.contains("did not quit"))
    }

    @Test func repairingAClosedProfileWhoseCopyIsInTheDockFixesTheDockIconAndTheIcon() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        await model.refresh()
        #expect(model.items.map(\.warnings)
            == [["Its icon is missing.", "The Dock icon opens the app copy, not the launcher."]])
        #expect(model.items.map(\.canFixDockIcon) == [true] && model.items.map(\.canRepair) == [true])
        await model.repair(try app.item(named: "Work"))
        #expect(app.scene.dock.tiles == [DockTile(opening: app.locations.launcher(of: app.work))])
        #expect(app.scene.icons.hasIcon(copyOfWork))
        #expect(model.notice == "The Dock icon of Brave Work now opens its launcher. The icon of Brave Work was set again.")
        #expect(model.items.map(\.warnings) == [[]] && model.items.map(\.canFixDockIcon) == [false])
        #expect(model.activity.problem == nil && !app.longWork.isRunning)
    }

    @Test func repairingAClosedProfileWhoseIconIsThereFixesOnlyItsDockIconAndCanStillSetTheIconAgain() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.icons.giveIcon(to: copyOfWork)
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        let item = try app.item(named: "Work")
        #expect(item.canRestoreIcon && !item.repairSetsTheIcon)
        #expect(item.repairHelp == "Repair Brave Work: make the Dock icon open the launcher")
        await model.repair(item)
        #expect(app.scene.dock.tiles == [DockTile(opening: app.locations.launcher(of: app.work))])
        #expect(app.scene.icons.calls.isEmpty)
        #expect(model.notice == "The Dock icon of Brave Work now opens its launcher.")
        let afterwards = try app.item(named: "Work")
        #expect(afterwards.canRepair && afterwards.repairSetsTheIcon)
        #expect(afterwards.repairHelp == "Repair Brave Work: set the icon again")
    }

    @Test func theWarningAboutACopyWithoutItsLauncherNamesTheBrowserOfTheProfile() {
        defer { app.remove() }
        let chrome = ProfileItem(summary: ProfileSummary(name: app.work, browser: .chrome, appVersion: "158.0.1.2",
                                                         isRunning: false, missingParts: [],
                                                         runsWithoutItsLauncher: true))
        #expect(chrome.warnings == ["Chrome was started from its app copy without the launcher. It uses other data."])
    }

    @Test func repairingARunningProfileFixesOnlyItsDockIcon() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.running = [copyOfWork]
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        let item = try app.item(named: "Work")
        #expect(item.canRepair && !item.canRestoreIcon)
        await model.repair(item)
        #expect(app.scene.dock.tiles == [DockTile(opening: app.locations.launcher(of: app.work))])
        #expect(app.scene.icons.calls.isEmpty)
        #expect(model.notice == "The Dock icon of Brave Work now opens its launcher.")
        #expect(model.items.map(\.warnings) == [["Its icon is missing. Quit it and open it again to get it back."]])
        #expect(model.items.map(\.canRepair) == [false] && model.activity.problem == nil)
    }

    @Test func nothingIsRepairedWhenNoTileOpensTheCopyOrTheLauncherIsGoneWhileTheProfileRuns() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.apps.running = [copyOfWork]
        let untroubled = try app.item(named: "Work")
        #expect(!untroubled.canFixDockIcon && !untroubled.canRepair)
        await model.repair(untroubled)
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        try FileManager.default.removeItem(at: app.locations.launcher(of: app.work))
        let withoutLauncher = try app.item(named: "Work")
        #expect(!withoutLauncher.canFixDockIcon && !withoutLauncher.canRepair)
        #expect(withoutLauncher.warnings.contains("The Dock icon opens the app copy, not the launcher."))
        await model.repair(withoutLauncher)
        #expect(app.scene.dock.timesSaved == 0 && app.scene.icons.calls.isEmpty)
        #expect(model.notice == nil && model.activity.problem == nil)
    }

    @Test func aDockIconThatCannotBeFixedIsReportedInTheWindowAndTheIconIsLeftAlone() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        app.scene.dock.refuses = true
        await model.repair(try app.item(named: "Work"))
        #expect(model.notice == nil && model.activity.problem == "The fake Dock refused.")
        #expect(app.scene.icons.calls.isEmpty)
        #expect(model.items.map(\.warnings).first?.contains("The Dock icon opens the app copy, not the launcher.") == true)
    }

    @Test func anIconThatCannotBeRestoredIsReportedInTheWindowWithoutANotice() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.icons.refuses = true
        await model.repair(try app.item(named: "Work"))
        #expect(model.notice == nil)
        #expect(model.activity.problem == "The icon of \"Work\" could not be set. See \(app.locations.launcherLog.path).")
    }

    @Test func aRepairThatFixesTheDockIconButNotTheIconReportsTheIconAndShowsTheDockAsFixed() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        app.scene.icons.refuses = true
        await model.repair(try app.item(named: "Work"))
        #expect(app.scene.dock.tiles == [DockTile(opening: app.locations.launcher(of: app.work))])
        #expect(model.notice == nil)
        #expect(model.activity.problem == "The icon of \"Work\" could not be set. See \(app.locations.launcherLog.path).")
        #expect(model.items.map(\.warnings) == [["Its icon is missing."]])
    }

    @Test func aRowOffersRepairOnlyWhenRepairFixesWhatItWarnsAbout() throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(try app.item(named: "Work").repairFixesAWarning)
        app.scene.apps.running = [copyOfWork]
        #expect(try !app.item(named: "Work").repairFixesAWarning)
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        #expect(try app.item(named: "Work").repairFixesAWarning)
        app.scene.apps.running = []
        app.scene.dock.tiles = []
        app.scene.apps.inUseByOtherProcesses = [copyOfWork]
        #expect(try app.item(named: "Work").repairFixesAWarning)
        app.scene.apps.inUseByOtherProcesses = []
        try app.scene.icons.giveIcon(to: copyOfWork)
        let untroubled = try app.item(named: "Work")
        #expect(untroubled.warnings.isEmpty && untroubled.canRepair && !untroubled.repairFixesAWarning)
    }

    @Test func theHelpOfRepairSaysWhatItWillDo() throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(try app.item(named: "Work").repairHelp == "Repair Brave Work: set the icon again")
        app.scene.dock.tiles = [DockTile(opening: copyOfWork)]
        #expect(try app.item(named: "Work").repairHelp
            == "Repair Brave Work: make the Dock icon open the launcher, set the icon again")
        app.scene.apps.running = [copyOfWork]
        #expect(try app.item(named: "Work").repairHelp == "Repair Brave Work: make the Dock icon open the launcher")
        app.scene.dock.tiles = []
        #expect(try app.item(named: "Work").repairHelp == "Nothing of Brave Work can be repaired now")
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
