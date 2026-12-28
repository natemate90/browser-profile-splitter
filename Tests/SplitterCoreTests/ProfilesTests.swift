import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ProfilesAsAnAppUsesThemTests {
    let scene: ProfileScene
    let profiles: Profiles
    let work: ProfileName
    let blue: IconColour

    init() throws {
        scene = try ProfileScene()
        profiles = scene.profiles
        work = try #require(ProfileName("Work"))
        blue = try #require(IconColour("#3366CC"))
        try scene.makeMaster()
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test func listsAddsChangesAnIconPlansARemovalAndRemovesWithoutAnyQuestion() throws {
        defer { scene.remove() }
        #expect(try profiles.list().isEmpty)
        let added = try profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram)
        #expect(added.launcher == profiles.launcher(of: work, browser: .brave) && added.dataFolder == profiles.dataFolder(of: work))
        #expect(added.label.text == "Work" && added.reasonTheIconWasNotMade == nil && added.wasOpened)
        #expect(try profiles.list() == [ProfileSummary(
            name: work, browser: .brave, appVersion: ProfileScene.masterVersion, isRunning: false, missingParts: [], colour: blue,
            label: IconLabel("Work"), icon: scene.locations.icon(of: work), hasLogo: false,
            iconChanged: Files.lastChange(of: scene.locations.icon(of: work)), copyState: .current)])
        try profiles.changeIcon(IconRequest(name: work, colour: IconColour("#22AA44"), label: IconLabel("Lab")),
                                launcher: scene.launcherProgram)
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        #expect(plan.placesToRemove.count == 5 && plan.placesToRemove.contains(added.launcher))
        #expect(plan.keptDataFolder == added.dataFolder && !plan.deletesData && plan.dataBytes != nil)
        #expect(plan.reasonsThatStopIt.isEmpty && plan.leftAlone.isEmpty && !plan.hasNothingToRemove)
        let removed = try profiles.remove(plan, confirmation: nil).removed
        #expect(removed.count == 5 && removed.allSatisfy { !$0.outcome.isProblem })
        #expect(try profiles.list() == [ProfileSummary(name: work, browser: .brave, appVersion: nil, isRunning: false,
                                                       missingParts: [.launcher, .appCopy])])
        #expect(Files.isFolderNotLink(added.dataFolder))
    }

    @Test func theNamesColoursAndLabelsAFormTakesCanBeCheckedBeforeAnythingRuns() {
        defer { scene.remove() }
        #expect(ProfileName("../Work") == nil && ProfileName("Client A")?.text == "Client A")
        #expect(IconColour("blue") == nil && IconColour("#3366CC")?.text == "#3366CC")
        #expect(IconLabel("Far too long a label") == nil && IconLabel(startOf: work).text == "Work")
        for rule in [ProfileName.rule, IconColour.rule, IconLabel.rule] {
            #expect(!rule.contains("--") && rule.hasSuffix("."))
        }
    }

    @Test func aRunningProfileIsListedAsRunningAndItsPlanSaysWhatStopsIt() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.apps.running = [scene.locations.appCopy(of: work)]
        #expect(try profiles.list().first?.isRunning == true)
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        #expect(plan.reasonsThatStopIt == [.profileIsRunning(work, .brave)])
        #expect(plan.reasonsThatStopIt.map(\.sentence) == ["Brave Work is running. Quit it first."])
        #expect(!scene.exists(scene.locations.launcherLog))
    }

    @Test func aCopyOlderThanTheNewestAppToCopyFromHasAnUpdateReady() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(try profiles.list().map(\.copyState) == [.updateReady(version: ProfileScene.masterVersion)])
        try scene.makeBrave(at: scene.locations.installedBrave, version: "159.1.101.9")
        #expect(try profiles.list().map(\.copyState) == [.updateReady(version: "159.1.101.9")])
    }

    @Test func aChromeCopyOlderThanTheInstalledChromeHasAnUpdateReady() throws {
        defer { scene.remove() }
        try scene.makeInstalledChrome()
        try scene.makeGoogleUpdaterTool()
        _ = try profiles.add(NewProfile(name: work, browser: .chrome, colour: blue), launcher: scene.launcherProgram)
        #expect(try profiles.list().map(\.copyState) == [.current])
        try scene.makeInstalledChrome("159.0.8200.1")
        #expect(try profiles.list().map(\.copyState) == [.updateReady(version: "159.0.8200.1")])
    }

    @Test func anIncompleteProfileShowsNoUpdateState() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let incoming = scene.locations.incomingCopy(of: work, madeByProcess: 4242)
        try scene.makeBrave(at: incoming, version: ProfileScene.masterVersion)
        scene.apps.aliveProcesses = [4242]
        #expect(try profiles.list().map(\.copyState) == [.beingReplaced])
        try FileManager.default.removeItem(at: scene.locations.launcher(of: work))
        #expect(try profiles.list().map(\.missingParts) == [[.launcher]])
        #expect(try profiles.list().map(\.copyState) == [.current])
        try FileManager.default.removeItem(at: incoming)
        #expect(try profiles.list().map(\.copyState) == [.current])
    }

    @Test func aCopyThatIsNotOlderThanAnyAppToCopyFromIsCurrent() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work", version: ProfileScene.masterVersion)
        try scene.makeProfileAsTheBashInstallerDid("Personal", version: "160.1.102.1")
        try scene.write("bookmarks\n", to: scene.bookmarks(of: try scene.name("Client A")))
        #expect(try profiles.list().map(\.copyState) == [.current, .current, .current])
    }

    @Test func aCopyIsBeingReplacedWhileTheProcessThatMadeItsIncomingCopyIsAlive() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeProfileAsTheBashInstallerDid("Work-2")
        let incoming = scene.locations.incomingCopy(of: try scene.name("Work-2"), madeByProcess: 4242)
        try scene.makeBrave(at: incoming, version: ProfileScene.masterVersion)
        #expect(try profiles.list().map(\.name.text) == ["Work", "Work-2"])
        #expect(try profiles.list().allSatisfy { $0.copyState == .updateReady(version: ProfileScene.masterVersion) })
        scene.apps.aliveProcesses = [4242]
        #expect(try profiles.list().map(\.copyState) == [.updateReady(version: ProfileScene.masterVersion), .beingReplaced])
        let notIncoming = scene.locations.appCopies.appendingPathComponent(".incoming-Work-old.app")
        try FileManager.default.moveItem(at: incoming, to: notIncoming)
        #expect(try profiles.list().allSatisfy { $0.copyState == .updateReady(version: ProfileScene.masterVersion) })
    }

    @Test func theChangeDateOfAStoredIconIsListedWithIt() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let icon = scene.locations.icon(of: work)
        let changed = Date(timeIntervalSince1970: 1_800_000_000)
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: icon.path)
        #expect(try profiles.list().map(\.iconChanged) == [changed])
        try FileManager.default.removeItem(at: icon)
        let withoutIcon = try #require(try profiles.list().first)
        #expect(withoutIcon.icon == nil && withoutIcon.iconChanged == nil)
    }

    @Test func anIconIsLostWhenAPictureIsStoredAndTheCopyIsThereWithoutItsIcon() throws {
        defer { scene.remove() }
        for name in ["Client A", "Personal", "Work", "Work-2"] { try scene.makeProfileAsTheBashInstallerDid(name) }
        try scene.icons.giveIcon(to: scene.locations.appCopy(of: try scene.name("Client A")))
        try FileManager.default.removeItem(at: scene.locations.icon(of: try scene.name("Personal")))
        try FileManager.default.removeItem(at: scene.locations.appCopy(of: try scene.name("Work-2")))
        #expect(try profiles.list().map(\.name.text) == ["Client A", "Personal", "Work", "Work-2"])
        #expect(try profiles.list().map(\.iconIsLost) == [false, false, true, false])
    }

    @Test func anIconIsNotCalledLostWhileItsCopyIsBeingReplaced() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work", version: ProfileScene.masterVersion)
        #expect(try profiles.list().map(\.iconIsLost) == [true])
        try scene.makeBrave(at: scene.locations.incomingCopy(of: work, madeByProcess: 4242), version: ProfileScene.masterVersion)
        scene.apps.aliveProcesses = [4242]
        #expect(try profiles.list().map(\.copyState) == [.beingReplaced])
        #expect(try profiles.list().map(\.iconIsLost) == [false])
    }

    @Test func aCopyStartedWithoutItsLauncherIsFlaggedWhileThatProcessRuns() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let copy = scene.locations.appCopy(of: work)
        #expect(try profiles.list().map(\.runsWithoutItsLauncher) == [false])
        scene.apps.running = [copy]
        #expect(try profiles.list().map(\.runsWithoutItsLauncher) == [false])
        scene.apps.inUseByOtherProcesses = [copy]
        #expect(try profiles.list().map(\.runsWithoutItsLauncher) == [true])
        scene.apps.running = []
        #expect(try profiles.list().map(\.runsWithoutItsLauncher) == [true])
        #expect(try profiles.list().map(\.isRunning) == [false])
        try FileManager.default.removeItem(at: copy)
        #expect(try profiles.list().map(\.runsWithoutItsLauncher) == [false])
    }

    @Test func restoringAnIconSwapsInAFreshCopyThatCarriesTheStoredPictureEvenWhenTheIconIsThere() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let copy = scene.locations.appCopy(of: work)
        let fresh = scene.locations.incomingCopy(of: work, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        let versionBefore = try profiles.list().map(\.appVersion)
        try profiles.restoreIcon(work)
        #expect(scene.icons.calls.map(\.target) == [fresh] && scene.icons.calls.first?.picture == scene.locations.icon(of: work))
        #expect(scene.icons.hasIcon(copy) && !scene.exists(fresh))
        #expect(try profiles.list().map(\.iconIsLost) == [false])
        #expect(try profiles.list().map(\.appVersion) == versionBefore && versionBefore != [nil])
        try profiles.restoreIcon(work)
        #expect(scene.icons.calls.map(\.target) == [fresh, fresh])
        #expect(scene.icons.calls.map(\.targetTopFolder) == [["Contents"], ["Contents"]])
        #expect(scene.icons.hasIcon(copy) && !scene.exists(fresh))
        #expect(!scene.exists(scene.locations.profileCopyLock))
        #expect(scene.log.contains("Replaced the app copy of \"Work\" with a copy of itself that carries the stored icon."))
        #expect(scene.log.contains("Restoring the icon of \"Work\" finished."))
    }

    @Test func anUpdateIsRefusedWithoutACopyOrWhileTheProfileRuns() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeMaster()
        let copy = scene.locations.appCopy(of: work)
        scene.apps.running = [copy]
        #expect(refusal { try profiles.update(work) } == "quit Brave Work first, so its app copy can be replaced.")
        scene.apps.running = []
        try FileManager.default.removeItem(at: copy)
        #expect(refusal { try profiles.update(work) } == "no Brave copy for \"Work\". Add the profile first.")
    }

    @Test func aProfileStartedWhileItIsBeingUpdatedKeepsItsAppCopy() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeMaster()
        let copy = scene.locations.appCopy(of: work)
        let versionBefore = try profiles.list().map(\.appVersion)
        scene.icons.whenApplied = { [scene] in scene.apps.running = [copy] }
        #expect(refusal { try profiles.update(work) }?.contains("could not be replaced") == true)
        #expect(try profiles.list().map(\.appVersion) == versionBefore)
        #expect(try FileManager.default.contentsOfDirectory(atPath: scene.locations.appCopies.path) == ["Brave Work.app"])
        #expect(scene.log.contains("the profile was started meanwhile."))
    }

    @Test func restoringAnIconIsRefusedWhileTheProfileRuns() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.apps.running = [scene.locations.appCopy(of: work)]
        #expect(refusal { try profiles.restoreIcon(work) } == "quit Brave Work first, so its app copy can be replaced.")
        #expect(scene.icons.calls.isEmpty && scene.apps.askedToQuit.isEmpty)
        #expect(!scene.icons.hasIcon(scene.locations.appCopy(of: work)))
    }

    @Test func restoringAnIconIsRefusedWhileAnotherProcessRunsFromTheCopy() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.apps.inUseByOtherProcesses = [scene.locations.appCopy(of: work)]
        #expect(refusal { try profiles.restoreIcon(work) } == "quit Brave Work first, so its app copy can be replaced.")
        #expect(scene.icons.calls.isEmpty && !scene.icons.hasIcon(scene.locations.appCopy(of: work)))
    }

    @Test func aProfileStartedWhileItsIconIsBeingSetAgainKeepsItsAppCopy() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let copy = scene.locations.appCopy(of: work)
        scene.icons.whenApplied = { [scene] in scene.apps.running = [copy] }
        #expect(refusal { try profiles.restoreIcon(work) } == "quit Brave Work first, so its app copy can be replaced.")
        #expect(scene.icons.calls.count == 1 && !scene.icons.hasIcon(copy))
        #expect(try FileManager.default.contentsOfDirectory(atPath: scene.locations.appCopies.path) == ["Brave Work.app"])
        #expect(scene.log.contains("\"Work\" was started while its icon was being set again. Its app copy is left as it is."))
        #expect(!scene.log.contains("Replaced the app copy") && !scene.exists(scene.locations.profileCopyLock))
    }

    @Test func restoringAnIconIsRefusedWhenTheFreshCopyFailsItsSignatureCheckAndTheOldCopyStays() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let versionBefore = try profiles.list().map(\.appVersion)
        scene.verifier = TeamFileVerifier(rejectsFreshCopies: true)
        #expect(refusal { try scene.profiles.restoreIcon(work) }
            == "the icon of \"Work\" could not be set. See \(scene.locations.launcherLog.path).")
        #expect(scene.icons.calls.isEmpty && !scene.icons.hasIcon(scene.locations.appCopy(of: work)))
        #expect(try FileManager.default.contentsOfDirectory(atPath: scene.locations.appCopies.path) == ["Brave Work.app"])
        #expect(try profiles.list().map(\.appVersion) == versionBefore && versionBefore != [nil])
        #expect(scene.log.contains("Could not set the stored icon on \"Work\" again:"))
    }

    @Test func restoringAnIconIsRefusedWhenNoPictureIsStored() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: scene.locations.icon(of: work))
        #expect(refusal { try profiles.restoreIcon(work) } == "no icon is stored for \"Work\". Change its icon first.")
        #expect(scene.icons.calls.isEmpty)
        #expect(scene.log.contains("Restoring the icon of \"Work\" failed: no icon is stored for \"Work\"."))
    }

    @Test func restoringAnIconIsRefusedWhenTheCopyIsMissing() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: scene.locations.appCopy(of: work))
        #expect(refusal { try profiles.restoreIcon(work) } == "no Brave copy for \"Work\". Add the profile first.")
        #expect(scene.icons.calls.isEmpty)
    }

    @Test func restoringAnIconIsRefusedWhenTheCopyIsALinkAndNothingIsWrittenThroughIt() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let copy = scene.locations.appCopy(of: work)
        try FileManager.default.removeItem(at: copy)
        try FileManager.default.createSymbolicLink(at: copy, withDestinationURL: scene.locations.masterApp)
        #expect(refusal { try profiles.restoreIcon(work) } == "no Brave copy for \"Work\". Add the profile first.")
        #expect(scene.icons.calls.isEmpty && !scene.icons.hasIcon(scene.locations.masterApp))
    }

    @Test func restoringAnIconIsRefusedWhileAnotherUpdateRuns() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let lock = scene.locations.profileCopyLock
        try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.modificationDate: scene.now], ofItemAtPath: lock.path)
        #expect(refusal { try profiles.restoreIcon(work) } == "another update is running. Try again in a moment.")
        #expect(scene.icons.calls.isEmpty && scene.exists(lock))
    }

    @Test func anIconThatMacOSRefusesStopsTheRestoreAndIsLogged() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let versionBefore = try profiles.list().map(\.appVersion)
        scene.icons.refuses = true
        #expect(refusal { try profiles.restoreIcon(work) }
            == "the icon of \"Work\" could not be set. See \(scene.locations.launcherLog.path).")
        #expect(scene.log.contains("Could not set the stored icon on \"Work\" again: the fake icon was refused."))
        #expect(!scene.log.contains("Replaced the app copy") && !scene.exists(scene.locations.profileCopyLock))
        #expect(try FileManager.default.contentsOfDirectory(atPath: scene.locations.appCopies.path) == ["Brave Work.app"])
        #expect(try profiles.list().map(\.appVersion) == versionBefore && versionBefore != [nil])
    }

    @Test func aSummaryKnowsWhetherItsCopyIsNewerThanAnEarlierOne() {
        defer { scene.remove() }
        func summary(_ version: String?) -> ProfileSummary {
            ProfileSummary(name: work, browser: .brave, appVersion: version, isRunning: false, missingParts: [])
        }
        #expect(summary("159.1.101.10").hasNewerCopy(than: summary("159.1.101.9")))
        #expect(!summary("159.1.101.9").hasNewerCopy(than: summary("159.1.101.9")))
        #expect(!summary("159.1.101.9").hasNewerCopy(than: summary("159.1.101.10")))
        #expect(!summary("159.1.101.9").hasNewerCopy(than: summary(nil)))
        #expect(!summary(nil).hasNewerCopy(than: summary("159.1.101.9")))
    }

    @Test func aLogoIsFoundFirstAndThenGivenToTheNewProfile() throws {
        defer { scene.remove() }
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        guard case .found(let logo) = try profiles.findLogo(mine.path) else {
            Issue.record("the logo was not found")
            return
        }
        #expect(try profiles.storedLogo(of: work) == nil)
        _ = try profiles.add(NewProfile(name: work, colour: blue, newLogo: logo), launcher: scene.launcherProgram)
        #expect(try profiles.storedLogo(of: work) == scene.locations.logo(of: work))
        let second = try #require(ProfileName("Personal"))
        try scene.write(try TestPicture.png(width: 200, height: 200), to: scene.locations.logo(of: second))
        #expect(refusal { _ = try profiles.add(NewProfile(name: second, colour: blue, newLogo: logo), launcher: scene.launcherProgram) }
            == "a logo for \"Personal\" already exists: \(scene.locations.logo(of: second).path). Delete that file first.")
        #expect(refusal { try profiles.requireNoProfile(named: second) } == nil)
    }

    @Test func whatIsDoneAndWhatFailsIsWrittenToTheLauncherLog() throws {
        defer { scene.remove() }
        _ = try profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram)
        #expect(refusal { _ = try profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram) } != nil)
        _ = try profiles.remove(try profiles.removalPlan(for: work, deletingData: false), confirmation: nil)
        #expect(scene.log.contains("Adding the profile \"Work\" finished."))
        #expect(scene.log.contains("Adding the profile \"Work\" failed: a profile named \"Work\" already exists"))
        #expect(scene.log.contains("Moved \(scene.locations.appCopy(of: work).path) to the Trash as "))
        #expect(scene.log.contains("Removing the profile \"Work\" finished."))
    }

    @Test func aWarningFromAFailedAddIsShownAndLogged() throws {
        defer { scene.remove() }
        try scene.write("not a picture", to: scene.locations.masterApp.appendingPathComponent("Contents/Resources/app.icns"))
        let added = try profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram)
        #expect(added.reasonTheIconWasNotMade?.hasPrefix("cannot read ") == true)
        #expect(scene.log.contains("The icon of \"Work\" could not be made: cannot read "))
    }
}

@Suite struct DataDeletionTests {
    let scene: ProfileScene
    let profiles: Profiles
    let work: ProfileName
    let clientA: ProfileName

    init() throws {
        scene = try ProfileScene()
        profiles = scene.profiles
        work = try scene.name("Work")
        clientA = try scene.name("Client A")
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeProfileAsTheBashInstallerDid("Client A")
    }

    private var locations: Locations { scene.locations }

    private func bookmarksKept(_ profile: ProfileName) -> Bool {
        scene.text(of: scene.bookmarks(of: profile)) == "bookmarks of \(profile.text)\n"
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test func aPlanThatDeletesDataDoesNothingWithoutAConfirmation() throws {
        defer { scene.remove() }
        let before = scene.everyPathButTheLog()
        let plan = try profiles.removalPlan(for: work, deletingData: true)
        #expect(plan.deletesData && plan.dataFolder == locations.data(of: work) && plan.keptDataFolder == nil)
        #expect(refusal { _ = try profiles.remove(plan, confirmation: nil) }
            == "profile data is only removed after that was confirmed. Nothing was changed.")
        #expect(scene.everyPathButTheLog() == before && bookmarksKept(work))
    }

    @Test func aConfirmationMadeForThePlanLetsTheDataGoToTheTrash() throws {
        defer { scene.remove() }
        let plan = try profiles.removalPlan(for: work, deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        let removed = try profiles.remove(plan, confirmation: confirmation).removed
        #expect(removed.allSatisfy { !$0.outcome.isProblem })
        #expect(!scene.exists(locations.data(of: work)))
        #expect(scene.names(in: scene.trash).contains("Work"))
        #expect(bookmarksKept(clientA))
    }

    @Test func aConfirmationCountsOnlyForItsOwnPlan() throws {
        defer { scene.remove() }
        let before = scene.everyPathButTheLog()
        let planForWork = try profiles.removalPlan(for: work, deletingData: true)
        let planForClientA = try profiles.removalPlan(for: clientA, deletingData: true)
        let laterPlanForWork = try profiles.removalPlan(for: work, deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: planForWork))
        #expect(refusal { _ = try profiles.remove(planForClientA, confirmation: confirmation) } != nil)
        #expect(refusal { _ = try profiles.remove(laterPlanForWork, confirmation: confirmation) } != nil)
        #expect(scene.everyPathButTheLog() == before && bookmarksKept(work) && bookmarksKept(clientA))
    }

    @Test func noConfirmationCanBeMadeForAPlanThatKeepsTheData() throws {
        defer { scene.remove() }
        let keeping = try profiles.removalPlan(for: work, deletingData: false)
        #expect(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: keeping) == nil)
        try FileManager.default.removeItem(at: locations.data(of: clientA))
        let withoutData = try profiles.removalPlan(for: clientA, deletingData: true)
        #expect(!withoutData.deletesData && withoutData.dataFolder == nil)
        #expect(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: withoutData) == nil)
    }

    @Test func aPlanThatKeepsTheDataNeverHoldsTheDataFolder() throws {
        defer { scene.remove() }
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        #expect(!plan.placesToRemove.contains(locations.data(of: work)))
        #expect(!plan.placesToRemove.contains { $0.path.hasPrefix(locations.profileData.path) })
        _ = try profiles.remove(plan, confirmation: nil)
        #expect(bookmarksKept(work))
    }

    @Test func aProfileThatStartsRunningAfterThePlanWasMadeIsNotRemoved() throws {
        defer { scene.remove() }
        let before = scene.everyPathButTheLog()
        let plan = try profiles.removalPlan(for: work, deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        scene.apps.running = [locations.appCopy(of: work)]
        #expect(refusal { _ = try profiles.remove(plan, confirmation: confirmation) }
            == "Brave Work is running. Quit it first. Nothing was changed.")
        #expect(scene.everyPathButTheLog() == before && bookmarksKept(work))
    }

    @Test func anItemThatBecameALinkAfterThePlanWasMadeIsLeftAlone() throws {
        defer { scene.remove() }
        let plan = try profiles.removalPlan(for: work, deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        let movedData = scene.outside.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: locations.data(of: work), to: movedData)
        try FileManager.default.createSymbolicLink(at: locations.data(of: work), withDestinationURL: movedData)
        let removed = try profiles.remove(plan, confirmation: confirmation).removed
        #expect(removed.last == RemovedItem(place: locations.data(of: work), outcome: .changedSinceListed))
        #expect(removed.filter(\.outcome.isProblem).count == 1)
        #expect(scene.text(of: movedData.appendingPathComponent("Default/Bookmarks")) == "bookmarks of Work\n")
        #expect(Files.existsEvenAsLink(locations.data(of: work)))
        #expect(scene.log.contains("Left alone, it changed since the list was made: \(locations.data(of: work).path)"))
    }

    @Test func aFolderThatBecameALinkAfterThePlanWasMadeStopsTheRemoval() throws {
        defer { scene.remove() }
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        let moved = scene.outside.appendingPathComponent("moved-base")
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: locations.base, to: moved)
        try FileManager.default.createSymbolicLink(at: locations.base, withDestinationURL: moved)
        #expect(refusal { _ = try profiles.remove(plan, confirmation: nil) }
            == "\(locations.base.path) is a link or is not yours. Nothing was changed.")
        #expect(Files.isFolder(moved.appendingPathComponent("apps.noindex/Brave Work.app")))
        #expect(Files.isFolder(locations.launcher(of: work)))
    }

    @Test func aLinkOnThePathOfTheHomeFolderStopsPlanningAndRemoving() throws {
        defer { scene.remove() }
        let alias = scene.root.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: scene.root)
        let throughLink = Locations(home: alias.appendingPathComponent("home", isDirectory: true),
                                    systemApplications: scene.locations.systemApplications)
        var mac = scene.mac
        mac.locations = throughLink
        let linked = Profiles(mac: mac)
        let before = scene.everyPathButTheLog()
        #expect(refusal { _ = try linked.removalPlan(for: work, deletingData: true) }
            == "the path of the home folder holds a link: \(throughLink.home.path)")
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func dataThatIsAllThatIsLeftGivesAPlanWithNothingToRemove() throws {
        defer { scene.remove() }
        _ = try profiles.remove(try profiles.removalPlan(for: work, deletingData: false), confirmation: nil)
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        #expect(plan.hasNothingToRemove && plan.keptDataFolder == locations.data(of: work))
        #expect(refusal { _ = try profiles.removalPlan(for: try scene.name("Lab"), deletingData: false) }
            == "no profile named \"Lab\" was found.")
    }

    @Test func rootNeitherPlansNorRemoves() throws {
        defer { scene.remove() }
        let plan = try profiles.removalPlan(for: work, deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        scene.userID = 0
        let asRoot = scene.profiles
        #expect(refusal { _ = try asRoot.removalPlan(for: work, deletingData: true) } == "this must not run as root.")
        #expect(refusal { _ = try asRoot.remove(plan, confirmation: confirmation) } == "this must not run as root.")
        #expect(bookmarksKept(work) && Files.isFolder(locations.launcher(of: work)))
    }
}
