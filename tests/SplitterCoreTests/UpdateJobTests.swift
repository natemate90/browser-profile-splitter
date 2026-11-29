import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UpdateJobTests {
    let scene: ProfileScene
    let mac = FakeMac()
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }
    private var updates: Updates { Updates(tools: scene.systemTools(on: mac)) }
    private var service: String { "gui/\(getuid())/local.brave-profiles.update" }

    private func turnOn() throws -> UpdatesTurnedOn {
        try updates.turnOn(installing: scene.builtPsplit, and: scene.launcherProgram)
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func agentFacts() throws -> NSDictionary {
        let bytes = try Data(contentsOf: locations.updateAgent)
        return try #require(try PropertyListSerialization.propertyList(from: bytes, format: nil) as? NSDictionary)
    }

    private func program(of profile: ProfileName) -> String? {
        scene.text(of: locations.launcher(of: profile).appendingPathComponent("Contents/MacOS/launch"))
    }

    @Test func installsBothProgramsWhereTheDailyRunFindsThemWithoutABuildFolder() throws {
        defer { scene.remove() }
        let done = try turnOn()
        #expect(done.programs == [locations.installedPsplit, locations.installedLauncher])
        #expect(locations.installedPsplit.path.hasSuffix("/Library/Application Support/BraveProfiles/bin/psplit"))
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(try Data(contentsOf: locations.installedLauncher) == ProfileScene.launcherProgramBytes)
        #expect(scene.permissions(of: locations.installedPsplit) == 0o700)
        #expect(scene.permissions(of: locations.programs) == 0o700)
        #expect(scene.names(in: locations.programs) == ["Launcher", "psplit"])
        #expect(try FileDigest.sha256(of: locations.installedPsplit) == FileDigest.sha256(of: scene.builtPsplit))
    }

    @Test func theAgentFileKeepsTheLabelAndTheScheduleAndRunsTheInstalledPsplit() throws {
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
        #expect(try agentFacts() == expected)
        #expect(done.agentFile.path.hasSuffix("/Library/LaunchAgents/local.brave-profiles.update.plist"))
        #expect(scene.permissions(of: done.agentFile) == 0o644)
    }

    @Test func theScheduleIsTheOneOfTheBashAgentFile() throws {
        defer { scene.remove() }
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let bytes = try Data(contentsOf: repository.appendingPathComponent("local.brave-profiles.update.plist"))
        let old = try #require(try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
        let new = UpdateAgentFile(locations: locations).facts(running: locations.installedPsplit)
        #expect(Set(old.keys) == Set(new.keys))
        for key in ["Label", "StartCalendarInterval", "RunAtLoad", "ProcessType", "StandardOutPath"] {
            #expect(old[key] as? NSObject == new[key] as? NSObject)
        }
    }

    @Test func loadsTheJobThroughLaunchctlWithFixedArguments() throws {
        defer { scene.remove() }
        _ = try turnOn()
        let launchctl = URL(fileURLWithPath: "/bin/launchctl")
        #expect(mac.calls == [
            RecordingTools.Call(tool: launchctl, arguments: ["bootout", service]),
            RecordingTools.Call(tool: launchctl, arguments: ["bootstrap", "gui/\(getuid())", locations.updateAgent.path]),
        ])
        #expect(mac.jobIsLoaded)
    }

    @Test func aLoadedJobIsUnloadedFirstAndTheProgramsAreInPlaceBeforeItIsLoadedAgain() throws {
        defer { scene.remove() }
        mac.jobIsLoaded = true
        var installedWhenLoading = false
        mac.afterRunning = { [locations] call in
            if call.arguments.first == "bootstrap" { installedWhenLoading = Files.isFile(locations.installedPsplit) }
        }
        _ = try turnOn()
        #expect(mac.launchctlActions == ["bootout", "print", "bootstrap"])
        #expect(installedWhenLoading && mac.jobIsLoaded)
    }

    @Test func takesOverABashInstallAndRemovesTheOldScriptOnceTheSwiftJobIsLoaded() throws {
        defer { scene.remove() }
        try scene.makeUpdateJobAsTheBashInstallerDid()
        try scene.makeProfileAsTheBashInstallerDid("Work")
        mac.jobIsLoaded = true
        var scriptWasThereWhenLoading = false
        mac.afterRunning = { [locations] call in
            if call.arguments.first == "bootstrap" { scriptWasThereWhenLoading = Files.isFile(locations.bashUpdater) }
        }
        let done = try turnOn()
        #expect(done.replacedTheBashUpdater && done.bashUpdaterLeftBehind == nil && scriptWasThereWhenLoading)
        #expect(!scene.exists(locations.bashUpdater))
        #expect(try agentFacts()["ProgramArguments"] as? [String] == [locations.installedPsplit.path, "update"])
        #expect(scene.text(of: locations.updateStatus) == "last_result=ok\n")
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
    }

    @Test func theBashScriptStaysWhenMacOSRefusesToLoadTheSwiftJob() throws {
        defer { scene.remove() }
        try scene.makeUpdateJobAsTheBashInstallerDid()
        mac.refusesToLoad = true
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
            .create(for: personal, program: Data("an older launcher".utf8), icon: Data("icon".utf8))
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

    @Test func nothingIsInstalledWhenAProgramIsMissing() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.launcherProgram)
        #expect(refusal { _ = try turnOn() }
            == "the program Launcher was not found at \(scene.launcherProgram.path).")
        #expect(!scene.exists(locations.programs) && !scene.exists(locations.updateAgent) && mac.calls.isEmpty)
    }

    @Test func psplitRunFromItsInstalledPlaceIsNotCopiedOntoItself() throws {
        defer { scene.remove() }
        _ = try turnOn()
        let installedAt = try #require(Files.lastChange(of: locations.installedPsplit))
        _ = try updates.turnOn(installing: locations.installedPsplit, and: locations.installedLauncher)
        #expect(Files.lastChange(of: locations.installedPsplit) == installedAt)
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(scene.names(in: locations.programs) == ["Launcher", "psplit"])
    }

    @Test func refusesALinkWhereTheProgramsFolderBelongs() throws {
        defer { scene.remove() }
        try FileManager.default.createDirectory(at: scene.outside, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: locations.base, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: locations.programs, withDestinationURL: scene.outside)
        #expect(refusal { _ = try turnOn() } == "\(locations.programs.path) is a link or is not yours.")
        #expect(scene.names(in: scene.outside).isEmpty && mac.calls.isEmpty)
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
        try scene.makeUpdateJobAsTheBashInstallerDid()
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.write("log\n", to: locations.updateLog)
        try scene.write("errors\n", to: locations.updateAgentErrors)
        _ = try turnOn()
        let done = try updates.turnOff()
        #expect(done.jobWasLoaded && done.notRemoved.isEmpty && !mac.jobIsLoaded)
        #expect(done.keptMaster == locations.master && done.keptLog == locations.updateLog)
        #expect(scene.names(in: locations.base)
            == ["apps.noindex", "data", "icons", "launcher.log", "logos", "master.noindex", "update.log"])
        #expect(!scene.exists(locations.updateAgent))
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
        #expect(program(of: work) == "the launcher program")
    }

    @Test func turningOffWhenNothingIsLoadedSaysSo() throws {
        defer { scene.remove() }
        #expect(try updates.turnOff().jobWasLoaded == false)
        #expect(mac.launchctlActions == ["bootout"])
    }

    @Test func theStateSaysWhatIsLoadedWhatIsInstalledAndHowTheLastCheckWent() throws {
        defer { scene.remove() }
        #expect(try updates.state() == UpdatesState(
            jobIsLoaded: false, installedUpdater: nil, lastCheck: nil, lastResult: nil, lastMessage: "",
            lastSuccess: nil, latestVersion: nil, masterVersion: nil))
        try scene.makeUpdateJobAsTheBashInstallerDid()
        mac.jobIsLoaded = true
        #expect(try updates.state().installedUpdater == .bashScript)
        _ = try turnOn()
        try scene.makeBrave(at: locations.masterApp, version: "159.1.101.5")
        let status = UpdateStatus(text: "").recording(.network, "could not reach Brave: no answer", at: scene.now,
                                                      latestVersion: "1.101.6", masterVersion: "159.1.101.5")
        #expect(status.replace(locations.updateStatus))
        #expect(try updates.state() == UpdatesState(
            jobIsLoaded: true, installedUpdater: .psplit, lastCheck: scene.now, lastResult: .couldNotReachBrave,
            lastMessage: "could not reach Brave: no answer", lastSuccess: nil, latestVersion: "1.101.6",
            masterVersion: "159.1.101.5"))
    }

    @Test func theDigestThatComparesACopyWithItsOriginalIsSHA256() throws {
        defer { scene.remove() }
        let file = scene.root.appendingPathComponent("abc")
        try scene.write("abc", to: file)
        #expect(try FileDigest.sha256(of: file) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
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

@Suite struct InstalledUpdaterTests {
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
        #expect(InstalledUpdater.found(in: home.locations)?.kind == .bashScript)
    }

    @Test func theInstalledPsplitCountsBeforeTheBashScript() throws {
        defer { home.remove() }
        try home.installUpdater(at: home.locations.bashUpdater)
        try home.installUpdater()
        #expect(InstalledUpdater.found(in: home.locations)?.kind == .psplit)
    }

    @Test func withNoUpdaterTheMessageNamesThePsplitCommand() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 60, error: "")
        try FileManager.default.removeItem(at: home.locations.installedPsplit)
        #expect(problem == "The Brave updater is missing, so Brave gets no updates. Run psplit updates on.")
    }

    @Test func anOldBashJobThatNeverFinishedIsStillReported() throws {
        defer { home.remove() }
        try home.installUpdater(at: home.locations.bashUpdater, lastChanged: home.now.addingTimeInterval(-300_000))
        #expect(problem?.hasPrefix("The Brave updater was installed more than 3 days ago") == true)
    }
}
