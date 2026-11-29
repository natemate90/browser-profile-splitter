import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct MasterUpdateTests {
    let scene: UpdateScene

    init() throws {
        scene = try UpdateScene()
    }

    private var home: TestHome { scene.home }
    private var locations: Locations { scene.locations }

    private func statusValue(_ key: String) -> String? {
        scene.statusValue(key)
    }

    @Test func firstRunWithoutARegularBraveOrAMaster() throws {
        defer { home.remove() }
        try scene.goodDownload()
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(statusValue("last_result") == "ok")
        #expect(statusValue("last_success_epoch") == String(Timestamp.wholeSeconds(scene.now)))
        #expect(scene.tools.imageActions == ["attach", "detach"])
        #expect(scene.hasNoLeftovers)
        #expect(scene.output.contains("Brave in /Applications: not installed. That is fine."))
        #expect(scene.output.contains("Master: none yet."))
        #expect(scene.output.contains("Updated. The master is now Brave 159.1.101.5."))
    }

    @Test func replacesAMasterOlderThanTheAnnouncedVersion() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(scene.masterMarker.isEmpty)
        #expect(scene.hasNoLeftovers)
        #expect(scene.output.contains("Master: 158.1.100.59. It passes every check."))
        #expect(statusValue("latest_version") == "1.101.5")
        #expect(statusValue("master_version") == "159.1.101.5")
    }

    @Test func downloadsNothingWhenTheMasterHasTheAnnouncedVersion() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: scene.master, version: "159.1.101.5", build: "201.5")
        try home.write("old master", to: scene.master.appendingPathComponent("Contents/marker"))
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Nothing to do. The master is not older than 1.101.5."))
        #expect(scene.brave.imageRequests == 0)
        #expect(scene.masterMarker == "old master")
        #expect(statusValue("last_result") == "ok")
    }

    @Test func downloadsNothingWhenALowerVersionIsAnnounced() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: "157.1.99.1", build: "199.1")
        scene.brave.image = FakeImage.content(holding: "good")
        scene.announce(version: "1.99.1", build: "199.1", address: Brave.downloadAddress(ofBuild: "199.1"))
        try scene.oldMaster()
        #expect(scene.run() == 0)
        #expect(scene.brave.imageRequests == 0)
        #expect(scene.masterVersion == "158.1.100.59")
    }

    @Test func movesTheMasterUpThoughTheRegularBraveIsNewerStill() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        try scene.makeBrave(at: locations.installedBrave, version: "159.1.101.9", build: "201.9")
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(statusValue("last_result") == "ok")
        #expect(!scene.output.contains("no downgrade"))
        #expect(scene.output.contains("Brave in /Applications: 159.1.101.9. It plays no part in this decision."))
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Nothing to do."))
        #expect(scene.brave.imageRequests == 1)
    }

    @Test func makesAMasterThoughTheRegularBraveIsNewer() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: locations.installedBrave, version: "160.1.102.9", build: "202.9")
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(statusValue("last_result") == "ok")
    }

    @Test func saysWhenTheRegularBraveHasNoReadableVersion() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: locations.installedBrave, version: "unknown", build: "1.1")
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Brave in /Applications: present, but its version cannot be read. It is ignored."))
    }

    @Test func replacesAMasterThatFailsItsChecks() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: scene.master, version: "161.1.103.1", build: "203.1", team: "EVILTEAM99")
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Master: present, but it fails these checks:"))
        #expect(scene.output.contains("team id (it is not KL8N8XSYF4)"))
        #expect(scene.output.contains("It will be replaced."))
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(scene.hasNoLeftovers)
    }

    @Test func replacesAMasterThatIsALink() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let elsewhere = home.root.appendingPathComponent("Elsewhere.app", isDirectory: true)
        try scene.makeBrave(at: elsewhere, version: "161.1.103.1", build: "203.1")
        try FileManager.default.createDirectory(at: locations.master, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: scene.master, withDestinationURL: elsewhere)
        #expect(scene.run() == 0)
        #expect(scene.output.contains("app folder (it is a link or not a folder)"))
        #expect(Files.isFolderNotLink(scene.master))
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(BraveVersion.ofApp(at: elsewhere)?.description == "161.1.103.1")
    }

    @Test func tellsNetworkTroubleApartFromFailedChecks() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.brave.failuresBeforeAnswering = 99
        #expect(scene.run() == 1)
        #expect(scene.output.contains("Could not reach Brave: versions.brave.com gave no answer after several tries, "
                + "the host name could not be found."))
        #expect(statusValue("last_result") == "network")
        #expect(statusValue("last_error")?.hasPrefix("could not reach Brave") == true)
        #expect(scene.brave.requests.count == 4)
        #expect(scene.pauses == [5, 15, 45])
        #expect(scene.masterMarker == "old master")
    }

    @Test func succeedsWhenTheNetworkComesBackOnTheThirdTry() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.brave.failuresBeforeAnswering = 2
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(statusValue("last_result") == "ok")
        #expect(scene.pauses == [5, 15])
    }

    @Test func recordsNetworkTroubleWhenTheFeedGivesNoAnswer() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.brave.beforeAnswering = { [brave = scene.brave] address in
            if address.lastPathComponent == "appcast.xml" { brave.failuresBeforeAnswering = 1 }
        }
        #expect(scene.run() == 1)
        #expect(scene.output.contains("updates.bravesoftware.com gave no answer after several tries"))
        #expect(statusValue("last_result") == "network")
        #expect(statusValue("latest_version") == "1.101.5")
        #expect(scene.masterMarker == "old master")
    }

    @Test func recordsNetworkTroubleWhenTheImageDownloadBreaksOff() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.brave.imageFailure = .noAnswer(reason: FetchReason.noConnection)
        #expect(scene.run() == 1)
        #expect(statusValue("last_result") == "network")
        #expect(scene.output.contains("the download from updates-cdn.bravesoftware.com failed after several tries, "
                + "no connection could be made."))
        #expect(scene.output.contains("The download stopped. Trying again in 45 seconds."))
        #expect(scene.brave.imageRequests == 4)
        #expect(scene.pauses == [5, 15, 45])
        #expect(scene.masterMarker == "old master")
        #expect(scene.hasNoLeftovers)
        #expect(scene.tools.imageActions.isEmpty)
    }

    @Test func removesAHalfDownloadedImageBeforeTheNextTry() throws {
        defer { home.remove() }
        try scene.goodDownload()
        var leftoverSeenByALaterTry = false
        scene.brave.beforeAnswering = { [scene] address in
            guard address.pathExtension == "dmg" else { return }
            let work = scene.home.names(in: scene.locations.updateWork).first ?? ""
            let image = scene.locations.updateWork.appendingPathComponent("\(work)/\(Brave.diskImageFileName)")
            if scene.home.exists(image) { leftoverSeenByALaterTry = true }
            if scene.brave.imageRequests == 1 {
                try? scene.home.write("half", to: image)
                scene.brave.failuresBeforeAnswering = 1
            }
        }
        #expect(scene.run() == 0)
        #expect(scene.brave.imageRequests == 2)
        #expect(!leftoverSeenByALaterTry)
        #expect(scene.masterVersion == "159.1.101.5")
    }

    @Test func aLockFileLeftByADeadRunDoesNotBlock() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        try home.write("4242\n", to: locations.updateRunLock)
        try home.write("\(Timestamp.wholeSeconds(scene.now) - 90_000)\n", to: locations.updateBusySince)
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(!home.exists(locations.updateBusySince))
        #expect(scene.lockIsFree)
    }

    @Test func doesNothingWhileAnotherRunHoldsTheLock() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let otherRun = try #require(try UpdaterRunLock.take(at: locations.updateRunLock))

        #expect(scene.run() == 0)
        #expect(scene.output.contains("Another update run is in progress. Nothing was done."))
        #expect(scene.masterVersion == "158.1.100.59")
        #expect(scene.brave.requests.isEmpty)
        #expect(scene.text(of: locations.updateBusySince) == "\(Timestamp.wholeSeconds(scene.now))\n")
        #expect(!home.exists(locations.updateStatus))

        try home.write("\(Timestamp.wholeSeconds(scene.now) - 8_000)\n", to: locations.updateBusySince)
        #expect(scene.run() == 1)
        #expect(statusValue("last_result") == "failed")
        #expect(scene.status.contains("another update run has held the lock since"))
        #expect(scene.status.contains("It seems stuck."))
        #expect(scene.masterVersion == "158.1.100.59")

        otherRun.release()
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(statusValue("last_result") == "ok")
        #expect(!home.exists(locations.updateBusySince))
    }

    @Test func aRunOfTheBashUpdaterKeepsThisOneOut() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let bashRun = Process()
        bashRun.executableURL = URL(fileURLWithPath: "/usr/bin/lockf")
        bashRun.arguments = ["-k", "-s", locations.updateRunLock.path, "/bin/sleep", "5"]
        bashRun.standardOutput = FileHandle.nullDevice
        bashRun.standardError = FileHandle.nullDevice
        try bashRun.run()
        defer { bashRun.terminate() }
        var lockIsHeld = false
        for _ in 0..<100 where !lockIsHeld {
            usleep(50_000)
            let lock = try? UpdaterRunLock.take(at: locations.updateRunLock)
            lockIsHeld = lock == nil && home.exists(locations.updateRunLock)
            lock?.release()
        }
        try #require(lockIsHeld)
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Another update run is in progress. Nothing was done."))
        #expect(scene.masterVersion == "158.1.100.59")
        #expect(scene.brave.requests.isEmpty)
    }

    @Test func theBashLockToolIsKeptOutWhileThisUpdaterRuns() throws {
        defer { home.remove() }
        try scene.goodDownload()
        var statusOfLockTool: Int32?
        scene.brave.beforeAnswering = { [locations] address in
            guard address.pathExtension == "dmg" else { return }
            let lockTool = URL(fileURLWithPath: "/usr/bin/lockf")
            let arguments = ["-k", "-s", "-t", "0", locations.updateRunLock.path, "/usr/bin/true"]
            statusOfLockTool = try? ProcessToolRunner().run(lockTool, arguments).exitStatus
        }
        #expect(scene.run() == 0)
        #expect(statusOfLockTool == 75)
    }

    @Test func twoRunsStartedAtTheSameMomentDownloadOnce() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let secondBrave = FakeBrave()
        secondBrave.image = scene.brave.image
        secondBrave.version = scene.brave.version
        secondBrave.feed = scene.brave.feed
        let secondTools = FakeMacTools(images: home.root.appendingPathComponent("images", isDirectory: true))
        let secondRun = MasterUpdate(
            mode: .update, locations: locations, fetcher: secondBrave, verifier: TeamFileVerifier(), tools: secondTools,
            apps: RecordingApps(),
            system: UpdaterSystem(userID: getuid(), now: Date.init, pause: { _ in }, freeBytes: { _ in 800_000_000_000 }),
            output: Output(line: { _ in }, warning: { _ in }, downloadProgress: { _, _ in }), stop: StopRequest())
        let firstRun = scene.makeUpdate()
        DispatchQueue.concurrentPerform(iterations: 2) { index in
            _ = index == 0 ? firstRun.run() : secondRun.run()
        }
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(scene.brave.imageRequests + secondBrave.imageRequests == 1)
        #expect(scene.hasNoLeftovers)
    }

    @Test func checkModeChangesNothing() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let before = try everyFile(under: home.root)
        #expect(scene.run(.checkOnly) == 0)
        #expect(scene.output.hasPrefix("Check only. Nothing will be changed."))
        #expect(scene.output.contains("A run without --check would download \(UpdateScene.downloadAddress) (0 MB), "
                + "check it and make it the master."))
        #expect(scene.output.hasSuffix("Check only. Nothing was changed."))
        #expect(scene.brave.imageRequests == 0)
        #expect(scene.masterVersion == "158.1.100.59")
        #expect(!home.exists(locations.updateStatus))
        #expect(!home.exists(locations.updateLog))
        #expect(!home.exists(locations.updateRunLock))
        #expect(!home.exists(locations.updateWork))
        #expect(scene.tools.imageActions.isEmpty)
        #expect(try everyFile(under: home.root) == before)
    }

    @Test func checkModeWritesNothingWhenItFailsOrHasNothingToDo() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: scene.master, version: "159.1.101.5", build: "201.5")
        try home.write("left by the bash updater", to: locations.reopenMessageOfBashUpdater)
        let before = try everyFile(under: home.root)
        #expect(scene.run(.checkOnly) == 0)
        #expect(scene.output.contains("Nothing to do."))
        scene.brave.version = "not a version"
        #expect(scene.run(.checkOnly) == 1)
        #expect(scene.output.contains("Failed: versions.brave.com did not answer with a version number."))
        scene.brave.failuresBeforeAnswering = 99
        #expect(scene.run(.checkOnly) == 1)
        #expect(scene.output.contains("Could not reach Brave:"))
        #expect(try everyFile(under: home.root) == before)
    }

    @Test func checkModeRunsWhileAnotherRunHoldsTheLock() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let otherRun = try #require(try UpdaterRunLock.take(at: locations.updateRunLock))
        defer { otherRun.release() }
        #expect(scene.run(.checkOnly) == 0)
        #expect(scene.output.contains("A run without --check would download"))
        #expect(!home.exists(locations.updateBusySince))
    }

    private func everyFile(under folder: URL) throws -> [String: Date] {
        let paths = try FileManager.default.subpathsOfDirectory(atPath: folder.path)
        return Dictionary(uniqueKeysWithValues: paths.compactMap { path in
            Files.lastChange(of: folder.appendingPathComponent(path)).map { (path, $0) }
        })
    }

    @Test func putsBackAMasterThatAnInterruptedRunMovedAside() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.makeBrave(at: locations.previousMaster(movedByProcess: 4242), version: "159.1.101.5", build: "201.5")
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Put back the master that an interrupted run had moved aside."))
        #expect(scene.brave.imageRequests == 0)
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(scene.hasNoLeftovers)
    }

    @Test func clearsWhatAnInterruptedRunLeftBehind() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let work = locations.updateWork.appendingPathComponent("work.LEFTOVER", isDirectory: true)
        try home.write("half", to: work.appendingPathComponent("Brave-Browser-arm64.dmg"))
        try home.write("mounted", to: work.appendingPathComponent("mnt/Brave Browser.app/Contents/Info.plist"))
        try scene.makeBrave(at: locations.incomingMaster(madeByProcess: 4242), version: "1.2.3.4", build: "1.1")
        try scene.makeBrave(at: locations.previousMaster(movedByProcess: 4242), version: "150.1.90.1", build: "190.1")
        #expect(scene.run() == 0)
        #expect(scene.tools.calls.first == RecordingTools.Call(
            tool: URL(fileURLWithPath: "/usr/bin/hdiutil"),
            arguments: ["detach", work.appendingPathComponent("mnt").path, "-force", "-quiet"]))
        #expect(scene.masterVersion == "159.1.101.5")
        #expect(scene.hasNoLeftovers)
        #expect(home.names(in: locations.master) == [Brave.appFileName])
    }

    @Test func namesAProfileThatStillRunsTheOldVersion() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let work = try #require(ProfileName("Work"))
        let personal = try #require(ProfileName("Personal"))
        let client = try #require(ProfileName("Client A"))
        try scene.makeBrave(at: locations.appCopy(of: work), version: "158.1.100.59", build: "200.59")
        try scene.makeBrave(at: locations.appCopy(of: personal), version: "158.1.100.59", build: "200.59")
        try scene.makeBrave(at: locations.appCopy(of: client), version: "159.1.101.5", build: "201.5")
        scene.apps.running = [locations.appCopy(of: work), locations.appCopy(of: client)]
        #expect(scene.run() == 0)
        let message = "Brave 1.101.5 is ready. Still running the old version: Work. "
            + "Quit and reopen each of these profiles to apply it."
        #expect(scene.output.contains(message))
        #expect(scene.log.contains(message))
        #expect(!home.exists(locations.reopenMessageOfBashUpdater))
    }

    @Test func namesEveryOutdatedRunningProfileInOrder() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let names = ["Work", "Client A", "Personal"]
        for name in names {
            let profile = try #require(ProfileName(name))
            try scene.makeBrave(at: locations.appCopy(of: profile), version: "158.1.100.59", build: "200.59")
            scene.apps.running.append(locations.appCopy(of: profile))
        }
        try scene.makeBrave(at: locations.appCopies.appendingPathComponent("Brave bad_name.app"), version: "1.1.1.1", build: "1.1")
        #expect(scene.run() == 0)
        #expect(scene.output.contains("Still running the old version: Client A, Personal, Work."))
    }

    @Test func namesNoProfileThatIsNotRunningAndRemovesTheMessageFileOfTheBashUpdater() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let work = try #require(ProfileName("Work"))
        try scene.makeBrave(at: locations.appCopy(of: work), version: "158.1.100.59", build: "200.59")
        try home.write("left by the bash updater", to: locations.reopenMessageOfBashUpdater)
        #expect(scene.run() == 0)
        #expect(!home.exists(locations.reopenMessageOfBashUpdater))
        #expect(!scene.output.contains("Still running"))
    }

    @Test func reportsDownloadProgressAsBytesSoFarAndTotal() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let total = scene.brave.image.count
        #expect(scene.run() == 0)
        #expect(scene.progress == [[total / 4, total], [total / 2, total], [total * 3 / 4, total], [total, total]])
        #expect(!scene.log.contains("#"))
        #expect(!scene.status.contains("#"))
    }

    @Test func keepsTheLastSuccessWhenALaterRunFails() throws {
        defer { home.remove() }
        try scene.goodDownload()
        #expect(scene.run() == 0)
        let success = try #require(statusValue("last_success"))
        let successSeconds = try #require(statusValue("last_success_epoch"))
        scene.now = scene.now.addingTimeInterval(86_400)
        scene.brave.version = "nonsense"
        #expect(scene.run() == 1)
        #expect(statusValue("last_result") == "failed")
        #expect(statusValue("last_success") == success)
        #expect(statusValue("last_success_epoch") == successSeconds)
        #expect(statusValue("last_error") == "versions.brave.com did not answer with a version number.")
        #expect(statusValue("last_error_time") == Timestamp.readable(scene.now))
        #expect(statusValue("last_check_epoch") == String(Timestamp.wholeSeconds(scene.now)))
        #expect(statusValue("latest_version") == "")
        #expect(statusValue("master_version") == "")
        let failure = try #require(statusValue("last_error"))
        scene.now = scene.now.addingTimeInterval(86_400)
        scene.announce()
        #expect(scene.run() == 0)
        #expect(statusValue("last_result") == "ok")
        #expect(statusValue("last_error") == failure)
        #expect(statusValue("last_success") == Timestamp.readable(scene.now))
    }

    @Test func writesTheStatusKeysInTheOrderTheBashUpdaterUses() throws {
        defer { home.remove() }
        try scene.goodDownload()
        #expect(scene.run() == 0)
        let keys = scene.status.split(separator: "\n").map { String($0.prefix { $0 != "=" }) }
        #expect(keys == ["last_check", "last_check_epoch", "last_result", "last_message", "last_success",
                         "last_success_epoch", "last_error", "last_error_time", "latest_version", "master_version"])
        #expect(statusValue("last_message") == "Updated. The master is now Brave 159.1.101.5.")
        #expect(UpdateStatus.read(from: locations.updateStatus).result == .ok)
    }

    @Test func logsEveryLineItSaysWithATime() throws {
        defer { home.remove() }
        try scene.goodDownload()
        #expect(scene.run() == 0)
        let lines = scene.log.split(separator: "\n").map(String.init)
        #expect(lines.count == scene.printed.count)
        #expect(lines.allSatisfy { $0.hasPrefix(Timestamp.readable(scene.now) + " ") })
        #expect(lines.last == "\(Timestamp.readable(scene.now)) Updated. The master is now Brave 159.1.101.5.")
    }

    @Test func startsTheLogAfreshWhenItIsLargerThan512KB() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let earlier = String(repeating: "x", count: UpdaterMessages.largestLogSize + 1)
        try home.write(earlier, to: locations.updateLog)
        #expect(scene.run() == 0)
        #expect(scene.text(of: LogFile(locations.updateLog).earlierFile) == earlier)
        #expect(LogFile(locations.updateLog).earlierFile.lastPathComponent == "update.log.1")
        #expect(scene.log.hasPrefix(Timestamp.readable(scene.now)))
    }

    @Test func refusesToStartWhenTheBaseFolderIsALink() throws {
        defer { home.remove() }
        try scene.goodDownload()
        let elsewhere = home.root.appendingPathComponent("elsewhere", isDirectory: true)
        try FileManager.default.moveItem(at: locations.base, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: locations.base, withDestinationURL: elsewhere)
        #expect(scene.run() == 2)
        #expect(scene.warnings == ["Stopped: \(locations.base.path) is a link or is not yours."])
        #expect(scene.printed.isEmpty)
        #expect(scene.brave.requests.isEmpty)
        #expect(home.names(in: elsewhere) == ["apps.noindex", "data"])
    }

    @Test(arguments: [MasterUpdate.Mode.update, .checkOnly])
    func refusesToStartAsRoot(_ mode: MasterUpdate.Mode) throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.userID = 0
        #expect(scene.run(mode) == 2)
        #expect(scene.warnings == ["Stopped: do not run this with sudo."])
        #expect(scene.brave.requests.isEmpty)
        #expect(home.names(in: locations.base) == ["apps.noindex", "data", "master.noindex"])
    }

    @Test func refusesToStartWithoutAValidHomeFolder() throws {
        defer { home.remove() }
        let missing = Locations(home: home.root.appendingPathComponent("missing", isDirectory: true))
        #expect(scene.makeUpdate(in: missing).run() == 2)
        #expect(scene.warnings == ["Stopped: the home folder is not valid."])
        #expect(!home.exists(missing.home))
        let file = home.root.appendingPathComponent("file")
        try home.write("not a folder", to: file)
        #expect(scene.makeUpdate(.checkOnly, in: Locations(home: file)).run() == 2)
        #expect(scene.brave.requests.isEmpty)
    }

    @Test func recordsAFailureWhenTheLockCannotBeTaken() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        let target = home.root.appendingPathComponent("target")
        try FileManager.default.createSymbolicLink(at: locations.updateRunLock, withDestinationURL: target)
        #expect(scene.run() == 1)
        #expect(scene.output.contains("Failed: the lock could not be taken:"))
        #expect(statusValue("last_result") == "failed")
        #expect(statusValue("last_error")?.hasPrefix("the lock could not be taken:") == true)
        #expect(scene.brave.requests.isEmpty)
        #expect(scene.masterMarker == "old master")
        #expect(!home.exists(target))
    }

    @Test func recordsAnErrorNobodyExpected() throws {
        defer { home.remove() }
        try scene.goodDownload()
        try scene.oldMaster()
        scene.brave.unexpectedError = CocoaError(.featureUnsupported)
        #expect(scene.run() == 1)
        #expect(scene.output.contains("Failed: the updater stopped unexpectedly:"))
        #expect(statusValue("last_result") == "failed")
        #expect(statusValue("last_error")?.hasPrefix("the updater stopped unexpectedly:") == true)
        #expect(scene.brave.requests.count == 1)
        #expect(scene.masterMarker == "old master")
        #expect(scene.lockIsFree)
    }

    @Test func saysRetryNoticesAndWarningsThroughTheGivenOutput() throws {
        defer { home.remove() }
        try scene.goodDownload()
        scene.brave.failuresBeforeAnswering = 1
        scene.tools.refusesToDetach = true
        #expect(scene.run() == 0)
        #expect(scene.warnings.first == "No answer from Brave. Trying again in 5 seconds.")
        #expect(scene.warnings.last?.hasPrefix("Warning: the disk image at") == true)
        #expect(scene.warnings.count == 2)
    }

    @Test func theShippedCodeReadsNoEnvironmentVariable() throws {
        defer { home.remove() }
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources", isDirectory: true)
        let files = try #require(FileManager.default.subpaths(atPath: sources.path)).filter { $0.hasSuffix(".swift") }
        try #require(files.contains("SplitterCore/Updater/MasterUpdate.swift") && files.contains("psplit/main.swift"))
        for file in files {
            let code = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
            #expect(!code.contains("environment"), "\(file)")
            #expect(!code.contains("getenv"), "\(file)")
        }
    }
}
