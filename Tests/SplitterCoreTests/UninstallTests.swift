import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UninstallTests {
    let scene: ProfileScene
    let before: [String]

    init() throws {
        scene = try ProfileScene()
        try scene.makeEverythingAsTheBashScriptsDid()
        try scene.makeTheSwiftMadePieces()
        scene.system.appsOpeningWebLinks = ["http": scene.otherBrowser, "https": scene.otherBrowser]
        scene.system.jobIsLoaded = true
        before = scene.everyPathButTheLog()
    }

    private var locations: Locations { scene.locations }
    private var mac: FakeLaunchdAndRouter { scene.system }
    private var uninstall: Uninstall { Uninstall(mac: scene.mac) }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func perform(_ plan: RemovalPlan, _ confirmation: DataDeletionConfirmation? = nil) throws -> RemovalResult {
        try uninstall.perform(plan, confirmation: confirmation, userSaysAnotherBrowserIsTheDefault: false)
    }

    @Test func thePlanListsBashMadeAndSwiftMadePiecesAndChangesNothing() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: false)
        #expect(plan.subject == .everything)
        #expect(plan.movedToTrash.map(\.lastPathComponent) == [
            "Brave Client A.app", "Brave Personal 2.app", "Brave Work.app", "apps.noindex", "master.noindex",
            "icons", "logos", "previous.noindex", "icon-tool", "update.log", "update.log.1",
        ])
        #expect(plan.deletedForGood == [
            locations.updateAgent, locations.bashUpdater, locations.updateStatus, locations.updateRunLock,
            locations.notices, locations.updateWork, locations.programs, locations.routerApp,
        ])
        #expect(plan.keptData.map(\.profile.text) == ["Client A", "Personal 2", "Work"] && !plan.deletesData)
        #expect(plan.leftAlone == [
            LeftAloneItem(place: scene.oldShortcut, reason: "not a launcher made by the installer"),
            LeftAloneItem(place: scene.appWithAnotherIdentifier, reason: "not a launcher made by the installer"),
            LeftAloneItem(place: scene.unknownFile, reason: "not made by this tool"),
        ])
        #expect(plan.reasonsThatStopIt.isEmpty && !plan.needsWordThatAnotherBrowserIsTheDefault)
        #expect(scene.everyPathButTheLog() == before && mac.calls.isEmpty)
    }

    @Test func removesEverythingOfBothKindsAndKeepsEveryDataFolder() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: false)
        let done = try perform(plan)
        #expect(done.problemCount == 0 && done.notDeleted.isEmpty && done.reasonTheRouterStays == nil)
        #expect(scene.everythingOfOursIsGone && scene.strangersAreKept)
        #expect(scene.bookmarksAreKept(of: "Work") && scene.bookmarksAreKept(of: "Client A"))
        #expect(scene.bookmarksAreKept(of: "Personal 2"))
        #expect(!mac.jobIsLoaded && mac.launchctlActions.first == "bootout")
        #expect(scene.names(in: scene.trash) == plan.movedToTrash.map(\.lastPathComponent).sorted())
        #expect(done.removed.allSatisfy { if case .movedToTrash = $0.outcome { return true } else { return false } })
    }

    @Test func aRunningRouterIsQuitByTheRunItselfAndNeverStopsIt() throws {
        defer { scene.remove() }
        mac.routerIsRunning = true
        let plan = try uninstall.plan(deletingData: false)
        #expect(plan.reasonsThatStopIt.isEmpty && mac.quitRequests == 0)
        #expect(try perform(plan).problemCount == 0)
        #expect(mac.quitRequests == 1 && !mac.routerIsRunning && !scene.exists(locations.routerApp))
    }

    @Test func theStepsRunInTheOrderJobThenRouterThenTrash() throws {
        defer { scene.remove() }
        var notes: [String] = []
        let output = Output(line: { notes.append($0) }, warning: { _ in })
        let uninstall = Uninstall(mac: scene.mac, output: output)
        _ = try uninstall.perform(try uninstall.plan(deletingData: false), confirmation: nil,
                                  userSaysAnotherBrowserIsTheDefault: false)
        #expect(notes == ["Stopping the daily update run.", "Quitting and removing the link router.",
                          "Moving the rest to the Trash."])
        #expect(mac.toolNames == ["launchctl", "launchctl", "lsregister"])
    }

    @Test func dataIsOnlyRemovedWithTheConfirmationMadeForThisPlan() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: true)
        let otherPlan = try uninstall.plan(deletingData: true)
        let keepingPlan = try uninstall.plan(deletingData: false)
        #expect(plan.deletesData && plan.keptData.isEmpty && plan.profileData.allSatisfy { $0.bytes != nil })
        #expect(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: keepingPlan) == nil)
        let notConfirmed = "profile data is only removed after that was confirmed. Nothing was changed."
        #expect(refusal { _ = try perform(plan) } == notConfirmed)
        let forOtherPlan = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: otherPlan))
        #expect(refusal { _ = try perform(plan, forOtherPlan) } == notConfirmed)
        #expect(scene.everyPathButTheLog() == before && mac.calls.isEmpty)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        let done = try perform(plan, confirmation)
        #expect(done.problemCount == 0 && !scene.exists(locations.profileData))
        #expect(scene.names(in: scene.trash).contains("Work"))
        #expect(scene.names(in: locations.base) == ["my-notes.txt"])
    }

    @Test func withNothingUnknownLeftTheWholeFolderGoes() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.unknownFile)
        let plan = try uninstall.plan(deletingData: true)
        let confirmation = try #require(DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan))
        #expect(try perform(plan, confirmation).problemCount == 0)
        #expect(!scene.exists(locations.base))
    }

    @Test func whatStopsItIsCheckedAgainAtTheMomentOfRemoving() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: false)
        scene.apps.running = [locations.appCopy(of: try scene.name("Client A"))]
        #expect(refusal { _ = try perform(plan) } == "Brave Client A is running. Quit it first. Nothing was changed.")
        scene.apps.running = []
        mac.appsOpeningWebLinks = ["http": locations.routerApp, "https": locations.routerApp]
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt == [.routerIsDefaultBrowser])
        #expect(refusal { _ = try perform(plan) }?.hasPrefix("Brave Link Router is still the default browser.") == true)
        mac.appsOpeningWebLinks = [:]
        #expect(refusal { _ = try perform(plan) } == "the default browser was not confirmed. Nothing was changed.")
        #expect(scene.everyPathButTheLog() == before && mac.calls.isEmpty)
    }

    @Test func aReasonIsAValueWithANeutralSentence() throws {
        defer { scene.remove() }
        let work = try scene.name("Work")
        scene.apps.running = [locations.appCopy(of: work)]
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt == [.profileIsRunning(work, .brave)])
        for reason in [StopReason.profileIsRunning(work, .brave), .updateIsRunning, .routerIsDefaultBrowser] {
            #expect(!reason.sentence.contains("psplit") && !reason.sentence.contains("pkill"))
        }
    }

    @Test func anUpdateRunInProgressStopsItAndTheCheckCreatesNoLockFile() throws {
        defer { scene.remove() }
        let held = try #require(try UpdaterRunLock.take(at: locations.updateRunLock))
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt == [.updateIsRunning])
        held.release()
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt.isEmpty)
        try scene.setPermissions(0o000, of: locations.updateRunLock)
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt.isEmpty)
        try FileManager.default.removeItem(at: locations.updateRunLock)
        #expect(try uninstall.plan(deletingData: false).reasonsThatStopIt.isEmpty)
        #expect(!scene.exists(locations.updateRunLock))
    }

    @Test func aRouterThatCannotBeRemovedIsCountedAndTheRestStillGoes() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: false)
        mac.routerIsRunning = true
        mac.routerRefusesToQuit = true
        let done = try perform(plan)
        #expect(done.problemCount == 2 && done.notDeleted == [locations.routerApp])
        #expect(done.reasonTheRouterStays
            == "the router is still running and did not quit. Quit it in Activity Monitor, then try again.")
        #expect(scene.exists(locations.routerApp) && !scene.exists(locations.appCopies))
    }

    @Test func aPlanForOneProfileIsNotTakenForEverything() throws {
        defer { scene.remove() }
        let plan = try scene.profiles.removalPlan(for: try scene.name("Work"), deletingData: false)
        #expect(refusal { _ = try perform(plan) } == "this plan does not remove everything. Nothing was changed.")
        #expect(refusal { _ = try scene.profiles.remove(try uninstall.plan(deletingData: false), confirmation: nil) }
            == "this plan does not remove one profile. Nothing was changed.")
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func aLinkWhereTheRouterFolderBelongsLosesOnlyTheLink() throws {
        defer { scene.remove() }
        let target = scene.outside.appendingPathComponent("router-settings", isDirectory: true)
        try FileManager.default.moveItem(at: locations.router, to: target)
        try FileManager.default.createSymbolicLink(at: locations.router, withDestinationURL: target)
        let keeping = try uninstall.plan(deletingData: false)
        #expect(!keeping.deletedForGood.contains(locations.router) && keeping.keptSettings == [locations.router])
        let plan = try uninstall.plan(deletingData: true)
        #expect(plan.deletedForGood.contains(locations.router) && !plan.movedToTrash.contains(locations.router))
        #expect(try perform(plan, DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan)).problemCount == 0)
        #expect(!scene.exists(locations.router) && scene.text(of: target.appendingPathComponent("order")) == "Work\n")
    }

    @Test func theLinkSettingsStayWithKeptDataAndGoWithDeletedData() throws {
        defer { scene.remove() }
        let keeping = try uninstall.plan(deletingData: false)
        #expect(keeping.keptSettings == [locations.router] && !keeping.movedToTrash.contains(locations.router))
        let deleting = try uninstall.plan(deletingData: true)
        #expect(deleting.keptSettings.isEmpty && deleting.movedToTrash.contains(locations.router))
        #expect(!keeping.listsTheSame(as: deleting))
        #expect(try perform(keeping).problemCount == 0)
        let settings = RouterSettings(folder: locations.router)
        #expect(settings.profileOrder.map(\.text) == ["Work"] && settings.switcherSeconds == 1.5)
        #expect(!scene.exists(locations.routerApp) && scene.everythingOfOursIsGone)
        let later = try uninstall.plan(deletingData: true)
        #expect(try perform(later, DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: later)).problemCount == 0)
        #expect(!scene.exists(locations.router) && !scene.exists(locations.profileData))
    }

    @Test func refusesToRunAsRoot() throws {
        defer { scene.remove() }
        let plan = try uninstall.plan(deletingData: false)
        scene.userID = 0
        #expect(refusal { _ = try uninstall.plan(deletingData: false) } == "this must not run as root.")
        #expect(refusal { _ = try perform(plan) } == "this must not run as root.")
        #expect(scene.everyPathButTheLog() == before)
    }
}

@Suite struct ExistingDataTests {
    let scene: ProfileScene
    let work: ProfileName
    let blue: IconColour

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        blue = try scene.colour("#3366CC")
        try scene.makeMaster()
    }

    private var locations: Locations { scene.locations }
    private var data: URL { locations.data(of: work) }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func keepData() throws -> [String] {
        try scene.write("bookmarks of Work\n", to: scene.bookmarks(of: work))
        try scene.write("key", to: data.appendingPathComponent("Local State"))
        try scene.setPermissions(0o750, of: data)
        return fingerprint()
    }

    private func fingerprint() -> [String] {
        let paths = (FileManager.default.subpaths(atPath: data.path) ?? []).sorted()
        let facts = ([""] + paths).map { path -> String in
            let place = path.isEmpty ? data : data.appendingPathComponent(path)
            let attributes = try? FileManager.default.attributesOfItem(atPath: place.path)
            let changed = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(path) \(scene.permissions(of: place) ?? 0) \(changed) \(scene.text(of: place) ?? "-")"
        }
        return facts
    }

    @Test func aProfileRemovedWithItsDataKeptCanBeAddedAgainAroundThatData() throws {
        defer { scene.remove() }
        _ = try scene.profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram)
        try scene.write("bookmarks of Work\n", to: scene.bookmarks(of: work))
        let plan = try scene.profiles.removalPlan(for: work, deletingData: false)
        _ = try scene.profiles.remove(plan, confirmation: nil)
        let kept = fingerprint()
        #expect(try scene.profiles.dataKeptWithoutProfile(named: work) == data)
        let added = try scene.profiles.add(NewProfile(name: work, colour: blue, usesExistingData: true), launcher: scene.launcherProgram)
        #expect(added.dataFolder == data && fingerprint() == kept)
        let listed = try #require(try scene.profiles.list().first)
        #expect(listed.name == work && listed.isComplete && listed.appVersion == ProfileScene.masterVersion)
        #expect(try scene.profiles.dataKeptWithoutProfile(named: work) == nil)
    }

    @Test func withoutTheFieldAnExistingDataFolderStillStopsTheAdd() throws {
        defer { scene.remove() }
        let kept = try keepData()
        #expect(refusal { _ = try scene.profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram) }
            == "a data folder for \"Work\" already exists: \(data.path). "
            + "A new profile only uses existing data when that is asked for. Choose another name, or ask for it.")
        #expect(fingerprint() == kept && scene.names(in: locations.launchers).isEmpty)
    }

    @Test func aFailedAddNeverRemovesOrAltersTheExistingData() throws {
        defer { scene.remove() }
        let kept = try keepData()
        try FileManager.default.createDirectory(at: locations.launchers, withIntermediateDirectories: true)
        try scene.setPermissions(0o500, of: locations.launchers)
        defer { try? scene.setPermissions(0o700, of: locations.launchers) }
        let reason = refusal { _ = try scene.profiles.add(NewProfile(name: work, colour: blue, usesExistingData: true), launcher: scene.launcherProgram) }
        #expect(reason?.hasSuffix("Nothing was set up.") == true)
        #expect(fingerprint() == kept)
        #expect(scene.names(in: locations.appCopies).isEmpty && scene.names(in: locations.launchers).isEmpty)
        #expect(scene.names(in: locations.profileData) == ["Work"])
    }

    @Test func aCopyThatFailsItsSignatureCheckLeavesTheExistingDataAsItWas() throws {
        defer { scene.remove() }
        let kept = try keepData()
        scene.verifier.rejectsFreshCopies = true
        #expect(refusal { _ = try scene.profiles.add(NewProfile(name: work, colour: blue, usesExistingData: true), launcher: scene.launcherProgram) }
            == "the copy of Brave failed its signature check. Nothing was set up.")
        #expect(fingerprint() == kept && scene.names(in: locations.appCopies).isEmpty)
    }

    @Test(arguments: ["missing", "link", "file", "other spelling"])
    func refusesDataThatIsNotARealFolderOfTheUserUnderThatName(_ kind: String) throws {
        defer { scene.remove() }
        try FileManager.default.createDirectory(at: locations.profileData, withIntermediateDirectories: true)
        try scene.write("outside\n", to: scene.outside.appendingPathComponent("Default/Bookmarks"))
        switch kind {
        case "link": try FileManager.default.createSymbolicLink(at: data, withDestinationURL: scene.outside)
        case "file": try scene.write("not a folder", to: data)
        case "other spelling": try scene.write("x", to: locations.profileData.appendingPathComponent("work/keep-me"))
        default: break
        }
        let before = scene.everyPathButTheLog()
        #expect(refusal { _ = try scene.profiles.add(NewProfile(name: work, colour: blue, usesExistingData: true), launcher: scene.launcherProgram) }
            == "the data folder of \"Work\" is missing, is a link or is not yours: \(data.path). Nothing was set up.")
        #expect(try scene.profiles.dataKeptWithoutProfile(named: work) == nil)
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func refusesWhenTheProfileIsNotOtherwiseAbsent() throws {
        defer { scene.remove() }
        _ = try scene.profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram)
        let before = scene.everyPathButTheLog()
        #expect(refusal { _ = try scene.profiles.add(NewProfile(name: work, colour: blue, usesExistingData: true), launcher: scene.launcherProgram) }
            == "a profile named \"Work\" already exists: \(locations.launcher(of: work).path). "
            + "Choose another name, or remove that profile first.")
        #expect(try scene.profiles.dataKeptWithoutProfile(named: work) == nil)
        #expect(scene.everyPathButTheLog() == before)
    }
}
