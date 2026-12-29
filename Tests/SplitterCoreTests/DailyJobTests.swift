import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct DailyJobTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }
    private var system: FakeLaunchdAndRouter { scene.system }
    private var updates: Updates { Updates(mac: scene.mac) }
    private var service: String { "gui/\(getuid())/local.brave-profiles.update" }

    private func turnOn() throws -> UpdatesTurnedOn {
        try updates.turnOn(installing: scene.shipped)
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func jobFacts() throws -> NSDictionary {
        let bytes = try Data(contentsOf: locations.updateAgent)
        return try #require(try PropertyListSerialization.propertyList(from: bytes, format: nil) as? NSDictionary)
    }

    private func program(of profile: ProfileName) -> String? {
        scene.text(of: locations.launcher(of: profile).appendingPathComponent("Contents/MacOS/launch"))
    }

    @Test func installsTheThreeProgramsWhereTheDailyRunFindsThemWithoutABuildFolder() throws {
        defer { scene.remove() }
        let done = try turnOn()
        #expect(done.programs == [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter])
        #expect(locations.installedPsplit.path.hasSuffix("/Library/Application Support/BraveProfiles/bin/psplit"))
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(scene.text(of: locations.installedLinkRouter) == "the link router program")
        #expect(try Data(contentsOf: locations.installedLauncher) == ProfileScene.launcherProgramBytes)
        #expect(done.programs.allSatisfy { scene.permissions(of: $0) == 0o700 })
        #expect(scene.permissions(of: locations.programs) == 0o700)
        #expect(scene.names(in: locations.programs) == ["Launcher", "LinkRouter", "installed-at", "psplit"])
        #expect(try FileDigest.sha256(of: locations.installedPsplit) == FileDigest.sha256(of: scene.builtPsplit))
    }

    @Test func theJobFileKeepsTheLabelAndTheScheduleAndRunsTheInstalledPsplit() throws {
        defer { scene.remove() }
        let done = try turnOn()
        let expected: NSDictionary = [
            "Label": "local.brave-profiles.update",
            "ProgramArguments": [locations.installedPsplit.path, "update"],
            "StartCalendarInterval": ["Hour": 11, "Minute": 17],
            "RunAtLoad": true,
            "ProcessType": "Background",
            "StandardOutPath": "/dev/null",
            "StandardErrorPath": locations.base.appendingPathComponent("update-agent.err").path,
        ]
        #expect(try jobFacts() == expected)
        #expect(done.jobFile.path.hasSuffix("/Library/LaunchAgents/local.brave-profiles.update.plist"))
        #expect(scene.permissions(of: done.jobFile) == 0o644)
    }

    @Test func loadsTheJobThroughLaunchctlWithFixedArguments() throws {
        defer { scene.remove() }
        _ = try turnOn()
        let launchctl = URL(fileURLWithPath: "/bin/launchctl")
        #expect(system.calls == [
            RecordingTools.Call(tool: launchctl, arguments: ["bootout", service]),
            RecordingTools.Call(tool: launchctl, arguments: ["bootstrap", "gui/\(getuid())", locations.updateAgent.path]),
        ])
        #expect(system.jobIsLoaded)
    }

    @Test func aLoadedJobIsUnloadedFirstAndTheProgramsAreInPlaceBeforeItIsLoadedAgain() throws {
        defer { scene.remove() }
        system.jobIsLoaded = true
        var installedWhenLoading = false
        system.afterRunning = { [locations] call in
            if call.arguments.first == "bootstrap" { installedWhenLoading = Files.isFile(locations.installedPsplit) }
        }
        _ = try turnOn()
        #expect(system.launchctlActions == ["bootout", "print", "bootstrap"])
        #expect(installedWhenLoading && system.jobIsLoaded)
    }

    @Test func takesOverABashInstallAndRemovesTheOldScriptOnceTheSwiftJobIsLoaded() throws {
        defer { scene.remove() }
        try scene.makeDailyJobAsTheBashInstallerDid()
        try scene.makeProfileAsTheBashInstallerDid("Work")
        system.jobIsLoaded = true
        var scriptWasThereWhenLoading = false
        system.afterRunning = { [locations] call in
            if call.arguments.first == "bootstrap" { scriptWasThereWhenLoading = Files.isFile(locations.bashUpdater) }
        }
        let done = try turnOn()
        #expect(done.replacedTheBashUpdater && done.bashUpdaterLeftBehind == nil && scriptWasThereWhenLoading)
        #expect(!scene.exists(locations.bashUpdater))
        #expect(try jobFacts()["ProgramArguments"] as? [String] == [locations.installedPsplit.path, "update"])
        #expect(scene.text(of: locations.updateStatus) == "last_result=ok\n")
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
    }

    @Test func theBashScriptStaysWhenMacOSRefusesToLoadTheSwiftJob() throws {
        defer { scene.remove() }
        try scene.makeDailyJobAsTheBashInstallerDid()
        system.refusesToLoad = true
        let reason = try #require(refusal { _ = try turnOn() })
        #expect(reason.hasPrefix("macOS refused to load the daily run. The file is at \(locations.updateAgent.path)."))
        #expect(scene.exists(locations.bashUpdater))
        #expect(scene.log.contains("Turning the daily update on failed: macOS refused to load the daily run."))
    }

    @Test func renewsTheProgramInBashMadeAndSwiftMadeLaunchersFromTheInstalledLauncher() throws {
        defer { scene.remove() }
        let personal = try scene.name("Personal")
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try LauncherApp(app: locations.launcher(of: personal))
            .create(for: personal, .brave, program: Data("an older launcher".utf8), icon: Data("icon".utf8),
                    signing: AdHocSigning(tools: system, verifier: scene.verifier))
        let stranger = locations.launchers.appendingPathComponent("Brave Lab (old shortcut).app", isDirectory: true)
        try scene.makeLauncher(at: stranger, identifier: "local.brave-profile.Profile-1", name: nil)
        try scene.makeApp(at: locations.routerApp, identifier: "local.brave-profiles.link-router")
        let done = try turnOn()
        #expect(done.launchers.renewed == [locations.launcher(of: personal), locations.launcher(of: work)])
        #expect(done.launchers.leftAlone == [stranger])
        #expect(program(of: work) == "the launcher program" && program(of: personal) == "the launcher program")
        #expect(scene.permissions(of: locations.launcher(of: work).appendingPathComponent("Contents/MacOS/launch")) == 0o755)
        #expect(scene.text(of: stranger.appendingPathComponent("Contents/MacOS/launch")) == "launch\n")
    }

    @Test func aLauncherWithTheRightProgramButNoValidSignatureOfItsOwnIsRenewed() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let launcher = locations.launcher(of: work)
        let differing = { scene.mac.launcherRenewal.launchers(differingFrom: scene.launcherProgram) }
        #expect(differing() == [launcher])
        _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram)
        #expect(differing().isEmpty)
        try FileManager.default.removeItem(at: FakeSignature.file(in: launcher))
        #expect(differing() == [launcher])
        system.refusesToSign = true
        #expect(refusal { _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram) }
            == "the launcher \(launcher.path) could not be renewed: the launcher could not be signed. "
            + "codesign said: the fake tool refused.")
        #expect(differing() == [launcher])
        system.refusesToSign = false
        _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram)
        #expect(differing().isEmpty)
    }

    @Test func aGoodLauncherStaysGoodWhenItsNewProgramCannotBeSigned() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram)
        try scene.write("a newer launcher", to: scene.launcherProgram)
        system.refusesToSign = true
        #expect(refusal { _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram) } != nil)
        #expect(program(of: work) == "the launcher program")
        #expect(LauncherApp(app: locations.launcher(of: work)).isSigned(accordingTo: scene.verifier))
        #expect(scene.mac.launcherRenewal.launchers(differingFrom: scene.launcherProgram) == [locations.launcher(of: work)])
    }

    @Test func aLinkWhereTheLaunchersBelongStopsItBeforeAnyLauncherProgramIsRewritten() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let moved = scene.outside.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: locations.launchers, to: moved)
        try FileManager.default.createSymbolicLink(at: locations.launchers, withDestinationURL: moved)
        let refused = "\(locations.launchers.path) is a link or is not yours. Nothing was changed."
        #expect(refusal { _ = try turnOn() } == refused)
        #expect(refusal { _ = try scene.profiles.renewLaunchers(with: scene.launcherProgram) } == refused)
        #expect(scene.text(of: moved.appendingPathComponent("Brave Work.app/Contents/MacOS/launch")) == "launch\n")
        #expect(!scene.exists(locations.programs) && system.calls.isEmpty)
    }

    @Test func aLauncherWhoseProgramFolderIsALinkIsLeftAlone() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let folder = locations.launcher(of: work).appendingPathComponent("Contents/MacOS", isDirectory: true)
        let moved = scene.outside.appendingPathComponent("MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder, to: moved)
        try FileManager.default.createSymbolicLink(at: folder, withDestinationURL: moved)
        let renewed = try scene.profiles.renewLaunchers(with: scene.launcherProgram)
        #expect(renewed.renewed.isEmpty && renewed.leftAlone == [locations.launcher(of: work)])
        #expect(scene.text(of: moved.appendingPathComponent("launch")) == "launch\n")
    }

    @Test func nothingIsInstalledWhenAProgramIsMissing() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.builtLinkRouter)
        #expect(refusal { _ = try turnOn() }
            == "the program LinkRouter was not found at \(scene.builtLinkRouter.path).")
        #expect(!scene.exists(locations.programs) && !scene.exists(locations.updateAgent) && system.calls.isEmpty)
    }

    @Test func aCopyThatDiffersFromItsOriginalIsNeverPutInPlace() throws {
        defer { scene.remove() }
        try scene.write("an earlier psplit", to: locations.installedPsplit)
        var programs = InstalledPrograms(locations: locations)
        programs.copy.write = { _, target, _ in
            try Data("damaged on the way".utf8).write(to: target)
        }
        #expect(refusal { try programs.install(scene.shipped, at: scene.now) }
            == "the copy of \(scene.builtPsplit.path) does not match the original (SHA-256). Nothing was installed.")
        #expect(scene.names(in: locations.programs) == ["psplit"])
        #expect(scene.text(of: locations.installedPsplit) == "an earlier psplit")
    }

    @Test func psplitRunFromItsInstalledPlaceIsNotCopiedOntoItself() throws {
        defer { scene.remove() }
        _ = try turnOn()
        let installedAt = try #require(Files.lastChange(of: locations.installedPsplit))
        let installed = ShippedPrograms(psplit: locations.installedPsplit, launcher: locations.installedLauncher,
                                        linkRouter: locations.installedLinkRouter)
        _ = try updates.turnOn(installing: installed)
        #expect(Files.lastChange(of: locations.installedPsplit) == installedAt)
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(scene.names(in: locations.programs) == ["Launcher", "LinkRouter", "installed-at", "psplit"])
    }

    @Test func refusesALinkWhereTheProgramsFolderBelongs() throws {
        defer { scene.remove() }
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: locations.base, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: locations.programs, withDestinationURL: scene.outside)
        #expect(refusal { _ = try turnOn() } == "\(locations.programs.path) is a link or is not yours.")
        #expect(scene.names(in: scene.outside).isEmpty && system.calls.isEmpty)
    }

    @Test func refusesToRunAsRoot() throws {
        defer { scene.remove() }
        scene.userID = 0
        #expect(refusal { _ = try turnOn() } == "this must not run as root.")
        #expect(refusal { _ = try updates.turnOff() } == "this must not run as root.")
        #expect(!scene.exists(locations.base))
    }

    @Test func turningOffLeavesWhatTheBashUninstallLeftAndRemovesTheInstalledPrograms() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try scene.makeDailyJobAsTheBashInstallerDid()
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.write("log\n", to: locations.updateLog)
        try scene.write("errors\n", to: locations.updateAgentErrors)
        _ = try turnOn()
        let done = try updates.turnOff()
        #expect(done.jobWasLoaded && done.notRemoved.isEmpty && !system.jobIsLoaded)
        #expect(done.keptMaster == locations.master && done.keptLog == locations.updateLog)
        #expect(scene.names(in: locations.base)
            == ["apps.noindex", "data", "icons", "launcher.log", "logos", "master.noindex", "update-status", "update.log"])
        #expect(try updates.state().lastResult == .succeeded)
        #expect(!scene.exists(locations.updateAgent))
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
        #expect(program(of: work) == "the launcher program")
    }

    @Test func turningOffWhenNothingIsLoadedSaysSo() throws {
        defer { scene.remove() }
        #expect(try updates.turnOff().jobWasLoaded == false)
        #expect(system.launchctlActions == ["bootout"])
    }

    @Test func theStateSaysWhatIsLoadedWhatIsInstalledAndHowTheLastCheckWent() throws {
        defer { scene.remove() }
        #expect(try updates.state() == UpdatesState(
            jobIsLoaded: false, installedUpdater: nil, lastCheck: nil, lastResult: nil, lastMessage: "",
            lastSuccess: nil, latestVersion: nil, masterVersion: nil, installedProgramsThatDiffer: [],
            launchersThatDiffer: []))
        try scene.makeDailyJobAsTheBashInstallerDid()
        system.jobIsLoaded = true
        #expect(try updates.state().installedUpdater == .bashScript)
        _ = try turnOn()
        try scene.makeBrave(at: locations.masterApp, version: "159.1.101.5")
        let status = UpdateStatus(text: "").recording(.network, "could not reach Brave: no answer", at: scene.now,
                                                      latestVersion: "1.101.6", masterVersion: "159.1.101.5")
        #expect(status.replace(locations.updateStatus))
        #expect(try updates.state(comparedWith: scene.shipped) == UpdatesState(
            jobIsLoaded: true, installedUpdater: .psplit, lastCheck: scene.now, lastResult: .couldNotReachBrave,
            lastMessage: "could not reach Brave: no answer", lastSuccess: nil, latestVersion: "1.101.6",
            masterVersion: "159.1.101.5", installedProgramsThatDiffer: [], launchersThatDiffer: []))
    }

    @Test func theStateNamesEveryInstalledPartThatDiffersFromWhatTheCallerShips() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let launcher = locations.launcher(of: work)
        #expect(try updates.state(comparedWith: scene.shipped).installedPartsThatDiffer
            == [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter, launcher])
        _ = try turnOn()
        #expect(try updates.state(comparedWith: scene.shipped).installedPartsAreCurrent)
        try scene.write("a newer launcher program", to: scene.launcherProgram)
        try scene.write("a newer link router program", to: scene.builtLinkRouter)
        #expect(try updates.state(comparedWith: scene.shipped).installedPartsThatDiffer
            == [locations.installedLauncher, locations.installedLinkRouter, launcher])
        #expect(try updates.state().installedPartsAreCurrent)
    }

    @Test func theDigestThatComparesACopyWithItsOriginalIsSHA256() throws {
        defer { scene.remove() }
        let file = scene.root.appendingPathComponent("abc")
        try scene.write("abc", to: file)
        #expect(try FileDigest.sha256(of: file) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}

@Suite struct InstallTimeTests {
    let scene: ProfileScene

    init() throws {
        scene = try ProfileScene()
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }

    private func problem(after seconds: TimeInterval) -> String? {
        UpdateWatch(locations: locations, now: scene.now.addingTimeInterval(seconds)).advice.problem?.text
    }

    @Test func aProgramBuiltLongAgoIsNotCalledInstalledLongAgo() throws {
        defer { scene.remove() }
        let builtLongAgo = scene.now.addingTimeInterval(-3_000_000)
        _ = try Updates(mac: scene.mac).turnOn(installing: scene.shipped)
        try FileManager.default.setAttributes([.modificationDate: builtLongAgo],
                                              ofItemAtPath: locations.installedPsplit.path)
        #expect(Files.lastChange(of: locations.installedPsplit) == builtLongAgo)
        #expect(scene.text(of: locations.installTime) == "\(Int(scene.now.timeIntervalSince1970))\n")
        #expect(problem(after: 60) == nil)
        #expect(problem(after: 2 * 86_400) == nil)
        #expect(problem(after: 4 * 86_400)?.hasPrefix("The Brave updater was installed more than 3 days ago") == true)
    }

    @Test func turningOnAgainStartsTheCountAfresh() throws {
        defer { scene.remove() }
        _ = try Updates(mac: scene.mac).turnOn(installing: scene.shipped)
        var later = scene.mac
        later.now = { [scene] in scene.now.addingTimeInterval(10 * 86_400) }
        _ = try Updates(mac: later).turnOn(installing: scene.shipped)
        #expect(problem(after: 11 * 86_400) == nil)
    }
}

@Suite struct RunLockAndStartedToolsTests {
    @Test func theLockIsFreeAfterReleaseEvenWhileAStartedToolStillHoldsACopyOfItsDescriptor() throws {
        let home = try TestHome()
        defer { home.remove() }
        try FileManager.default.createDirectory(at: home.locations.base, withIntermediateDirectories: true)
        let lock = try #require(try UpdaterRunLock.take(at: home.locations.updateRunLock))
        let copyAStartedToolHolds = dup(lock.descriptor)
        defer { close(copyAStartedToolHolds) }
        lock.release()
        let next = try UpdaterRunLock.take(at: home.locations.updateRunLock)
        #expect(next != nil)
        next?.release()
    }
}

@Suite struct DailyJobProgramTests {
    let home: TestHome

    init() throws {
        home = try TestHome()
    }

    private var problem: String? { UpdateWatch(locations: home.locations, now: home.now).advice.problem?.text }

    @Test func aWorkingBashJobIsNotCalledMissing() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 60, error: "")
        try FileManager.default.removeItem(at: home.locations.installedPsplit)
        try home.installUpdater(at: home.locations.bashUpdater)
        #expect(problem == nil)
        #expect(DailyJobProgram.found(in: home.locations)?.kind == .bashScript)
    }

    @Test func theInstalledPsplitCountsBeforeTheBashScript() throws {
        defer { home.remove() }
        try home.installUpdater(at: home.locations.bashUpdater)
        try home.installUpdater()
        #expect(DailyJobProgram.found(in: home.locations)?.kind == .psplit)
    }

    @Test func withNoUpdaterTheMessageNamesNoTerminalCommand() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 60, error: "")
        try FileManager.default.removeItem(at: home.locations.installedPsplit)
        #expect(problem == "The daily check for a new Brave is off, so Brave gets no updates. "
            + "Turn it on in Browser Profile Splitter, under Updates.")
        #expect(problem?.contains("again") == false && problem?.contains("psplit") == false)
    }

    @Test func anOldBashJobThatNeverFinishedIsStillReported() throws {
        defer { home.remove() }
        try home.installUpdater(at: home.locations.bashUpdater, lastChanged: home.now.addingTimeInterval(-300_000))
        #expect(problem?.hasPrefix("The Brave updater was installed more than 3 days ago") == true)
    }
}
