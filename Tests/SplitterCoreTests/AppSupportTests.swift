import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct AppSupportTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try #require(ProfileName("Work"))
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }
    private var profiles: Profiles { scene.profiles }
    private var router: RouterSetup { RouterSetup(mac: scene.mac) }
    private var updates: Updates { Updates(mac: scene.mac) }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test func theVersionIsThreeNumbers() {
        #expect(ProductVersion.text.wholeMatch(of: #/[0-9]+\.[0-9]+\.[0-9]+/#) != nil)
    }

    @Test func aColourIsBuiltFromItsThreeParts() {
        #expect(IconColour(red: 0.2, green: 0.4, blue: 0.8) == IconColour("#3366CC"))
        #expect(IconColour(red: -1, green: 2, blue: 0.5).text == "#00FF80")
        let blue = IconColour(red: 0.2, green: 0.4, blue: 0.8)
        #expect(IconColour(red: blue.red, green: blue.green, blue: blue.blue) == blue)
    }

    @Test func openingAProfileBringsItsLauncherToTheFront() throws {
        defer { scene.remove() }
        try profiles.open(work)
        #expect(scene.apps.broughtToFront == [locations.launcher(of: work)])
        scene.apps.refusesToOpen = true
        #expect(refusal { try profiles.open(work) } != nil)
    }

    @Test func quittingAProfileAsksItsAppCopyToQuit() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        try profiles.quit(work)
        #expect(scene.apps.askedToQuit == [locations.appCopy(of: work)] && scene.apps.running.isEmpty)
    }

    @Test func quittingAProfileAlsoQuitsOtherProcessesStartedFromItsAppCopy() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        scene.apps.inUseByOtherProcesses = [locations.appCopy(of: work)]
        try profiles.quit(work)
        #expect(!scene.apps.isInUse(locations.appCopy(of: work)))
    }

    @Test func aProfileThatDoesNotQuitIsNamed() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        scene.apps.refusesToQuit = true
        #expect(refusal { try profiles.quit(work) } == "Brave Work did not quit. Quit it yourself, then try again.")
    }

    @Test func theRouterAsksMacOSToBecomeTheDefaultBrowser() throws {
        defer { scene.remove() }
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        #expect(try router.askToBeTheDefaultBrowser() == .router)
        #expect(scene.system.askedToOpenWebLinks == [locations.routerApp])
    }

    @Test func aUserWhoKeepsTheOtherBrowserIsToldThatNothingChanged() throws {
        defer { scene.remove() }
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        scene.system.userKeepsTheOtherBrowser = true
        let said = refusal { _ = try router.askToBeTheDefaultBrowser() }
        #expect(said?.hasPrefix("macOS did not make Brave Link Router the default browser: ") == true)
    }

    @Test func onlyAnInstalledRouterAsksToBecomeTheDefaultBrowser() throws {
        defer { scene.remove() }
        #expect(refusal { _ = try router.askToBeTheDefaultBrowser() }
            == "the link router is not installed. Install it first.")
        #expect(scene.system.askedToOpenWebLinks.isEmpty)
    }

    @Test func theStateNamesProgramsAndLaunchersThatDifferApart() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let state = try updates.state(comparedWith: scene.shipped)
        #expect(state.installedProgramsThatDiffer
            == [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter])
        #expect(state.launchersThatDiffer == [locations.launcher(of: work)])
        #expect(state.installedPartsThatDiffer == state.installedProgramsThatDiffer + state.launchersThatDiffer)
    }

    @Test func theShortVersionIsTheOneBraveShowsItself() {
        #expect(Brave.shortVersion(ofAppVersion: "158.1.100.59") == "1.100.59")
        #expect(Brave.shortVersion(ofAppVersion: "1.100.59") == "1.100.59")
        #expect(Brave.shortVersion(ofAppVersion: "unknown") == "unknown")
        scene.remove()
    }

    @Test func theDailyRunTimeAndTheStoragePlacesComeFromOnePlace() {
        defer { scene.remove() }
        #expect(Updates.dailyRunTime == "11:17")
        let places = StoragePlaces(locations: locations)
        #expect(places.profileAppsAndRouter == locations.launchers && places.everythingElse == locations.base)
        #expect(places.dailyCheck.path.hasSuffix("/Library/LaunchAgents/local.brave-profiles.update.plist"))
    }

    @Test func theDailyCheckHasFourStates() throws {
        defer { scene.remove() }
        #expect(try updates.state().dailyCheck == .off)
        scene.system.jobIsLoaded = true
        #expect(try updates.state().dailyCheck == .loadedWithoutItsProgram)
        _ = try updates.turnOn(installing: scene.shipped)
        #expect(try updates.state().dailyCheck == .on)
        scene.system.jobIsLoaded = false
        #expect(try updates.state().dailyCheck == .installedButNotLoaded)
    }

    @Test func helpersOfAnAppBundleAreFoundInItsHelpersFolder() throws {
        defer { scene.remove() }
        let contents = scene.root.appendingPathComponent("Example.app/Contents", isDirectory: true)
        let program = contents.appendingPathComponent("MacOS/Example")
        try scene.write("main", to: program)
        #expect(ShippedPrograms(shippedWith: program) == ShippedPrograms(in: contents.appendingPathComponent("MacOS")))
        try scene.write("helper", to: contents.appendingPathComponent("Helpers/psplit"))
        let shipped = ShippedPrograms(shippedWith: program)
        #expect(shipped.psplit == contents.appendingPathComponent("Helpers/psplit"))
        #expect(shipped.launcher == contents.appendingPathComponent("Helpers/Launcher"))
        #expect(shipped.linkRouter == contents.appendingPathComponent("Helpers/LinkRouter"))
    }

    @Test func aHelperFindsTheOthersNextToItself() throws {
        defer { scene.remove() }
        let helpers = scene.root.appendingPathComponent("Example.app/Contents/Helpers", isDirectory: true)
        try scene.write("main", to: helpers.appendingPathComponent("../MacOS/Example"))
        try scene.write("helper", to: helpers.appendingPathComponent("psplit"))
        #expect(ShippedPrograms(shippedWith: helpers.appendingPathComponent("psplit")) == ShippedPrograms(in: helpers))
    }

    private func mark(_ file: URL) throws {
        let value = Array("0081;00000000;Browser;".utf8)
        try #require(setxattr(file.path, AppSupportTests.downloadMark, value, value.count, 0, 0) == 0)
        try #require(carriesTheDownloadMark(file))
    }

    private func carriesTheDownloadMark(_ file: URL) -> Bool {
        getxattr(file.path, AppSupportTests.downloadMark, nil, 0, 0, 0) >= 0
    }

    private static let downloadMark = "com.apple.quarantine"

    @Test func installedProgramsDoNotCarryTheDownloadMarkOfTheirOriginals() throws {
        defer { scene.remove() }
        try [scene.builtPsplit, scene.launcherProgram, scene.builtLinkRouter].forEach(mark)
        let done = try updates.turnOn(installing: scene.shipped)
        #expect(done.programs.count == 3 && !done.programs.contains(where: carriesTheDownloadMark))
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(scene.permissions(of: locations.installedPsplit) == 0o700)
    }

    @Test func theInstalledRouterDoesNotCarryTheDownloadMarkOfItsOriginal() throws {
        defer { scene.remove() }
        try mark(scene.builtLinkRouter)
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        let program = locations.routerApp.appendingPathComponent("Contents/MacOS/brave-link-router")
        #expect(!carriesTheDownloadMark(program) && scene.text(of: program) == "the link router program")
        #expect(scene.permissions(of: program) == 0o755)
    }

    @Test func aLauncherDoesNotCarryTheDownloadMarkOfItsOriginal() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try mark(scene.launcherProgram)
        _ = try profiles.add(NewProfile(name: work, colour: IconColour(red: 0.2, green: 0.4, blue: 0.8)),
                             launcher: scene.launcherProgram)
        #expect(!carriesTheDownloadMark(locations.launcher(of: work).appendingPathComponent("Contents/MacOS/launch")))
    }

    @Test func theDailyCheckIsNotTurnedOffWhileAnUpdateRuns() throws {
        defer { scene.remove() }
        _ = try updates.turnOn(installing: scene.shipped)
        let work = locations.updateWork.appendingPathComponent("work.1/download")
        try scene.write("half a download", to: work)
        let held = try #require(try UpdaterRunLock.take(at: locations.updateRunLock))
        #expect(throws: StoppedBy(reason: .updateIsRunning)) { _ = try updates.turnOff() }
        #expect(refusal { _ = try updates.turnOff() }
            == "An update run is in progress. Wait until it has finished. Nothing was changed.")
        #expect(scene.exists(locations.updateRunLock) && scene.text(of: work) == "half a download")
        #expect(scene.system.jobIsLoaded && scene.exists(locations.installedPsplit))
        #expect(try UpdaterRunLock.take(at: locations.updateRunLock) == nil)
        held.release()
        #expect(try updates.turnOff().notRemoved.isEmpty)
        #expect(!scene.exists(locations.updateRunLock) && !scene.exists(locations.updateWork))
    }

    @Test func aPlanListsTheSameUntilSomethingOnDiskChanges() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let shown = try profiles.removalPlan(for: work, deletingData: true)
        #expect(shown.listsTheSame(as: try profiles.removalPlan(for: work, deletingData: true)))
        #expect(!shown.listsTheSame(as: try profiles.removalPlan(for: work, deletingData: false)))
        try FileManager.default.removeItem(at: locations.icon(of: work))
        #expect(!shown.listsTheSame(as: try profiles.removalPlan(for: work, deletingData: true)))
    }

    private var parts: InstalledParts { InstalledParts(mac: scene.mac) }
    private var launcher: URL { locations.launcher(of: work) }

    @Test func nothingInstalledMeansNothingDiffers() throws {
        defer { scene.remove() }
        #expect(try parts.differing(from: scene.shipped).isEmpty)
        try parts.update(to: scene.shipped)
        #expect(!scene.exists(locations.base) && scene.system.calls.count == 2)
    }

    @Test func aLauncherOfTheScriptsIsRenewedWithoutTurningTheDailyCheckOn() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(try parts.differing(from: scene.shipped) == [launcher])
        try parts.update(to: scene.shipped)
        #expect(try parts.differing(from: scene.shipped).isEmpty)
        #expect(scene.text(of: launcher.appendingPathComponent("Contents/MacOS/launch")) == "the launcher program")
        #expect(!scene.system.jobIsLoaded && !scene.exists(locations.programs))
    }

    @Test func aDailyCheckOfTheScriptsIsTakenOver() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeDailyJobAsTheBashInstallerDid()
        scene.system.jobIsLoaded = true
        #expect(try parts.differing(from: scene.shipped)
            == [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter, launcher])
        try parts.update(to: scene.shipped)
        #expect(try parts.differing(from: scene.shipped).isEmpty)
        #expect(scene.system.jobIsLoaded && !scene.exists(locations.bashUpdater))
    }

    @Test func olderInstalledProgramsAndAnOlderRouterAreReplaced() throws {
        defer { scene.remove() }
        _ = try updates.turnOn(installing: scene.shipped)
        try scene.makeRouterAsTheBashInstallerDid()
        try scene.write("a newer psplit program", to: scene.builtPsplit)
        #expect(try parts.differing(from: scene.shipped) == [locations.installedPsplit, locations.routerApp])
        try parts.update(to: scene.shipped)
        #expect(try parts.differing(from: scene.shipped).isEmpty)
        #expect(scene.text(of: locations.installedPsplit) == "a newer psplit program")
    }
}
