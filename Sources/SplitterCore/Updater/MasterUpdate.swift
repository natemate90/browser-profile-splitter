import Foundation

final class MasterUpdate {
    enum Mode {
        case update
        case checkOnly
    }

    static let secondsUntilLockSeemsStuck = 7_200
    static let succeeded: Int32 = 0
    static let failed: Int32 = 1
    static let refusedToStart: Int32 = 2
    static let stoppedBySignalBase: Int32 = 128

    private let mode: Mode
    private let locations: Locations
    private let servers: BraveServers
    private let images: DiskImages
    private let check: MasterCheck
    private let masterFolder: MasterFolder
    private let replacement: MasterReplacement
    private let runningProfiles: OutdatedRunningProfiles
    private let messages: UpdaterMessages
    private let system: UpdaterSystem
    private let stop: StopRequest

    private var lock: UpdaterRunLock?
    private var latest = ""
    private var master: BraveVersion?

    init(mode: Mode, locations: Locations, fetcher: Fetcher, verifier: SignatureVerifier, tools: ToolRunner,
         apps: Apps, system: UpdaterSystem, output: UpdaterOutput, stop: StopRequest) {
        let log = LogFile(locations.updateLog, startingAfreshAbove: UpdaterMessages.largestLogSize)
        let messages = UpdaterMessages(output: output, log: mode == .update ? log : nil, now: system.now)
        let servers = BraveServers(fetcher: fetcher, retries: Retries(pause: system.pause), messages: messages)
        let images = DiskImages(tools: tools)
        let check = MasterCheck(verifier: verifier, gatekeeper: Gatekeeper(tools: tools), messages: messages)
        let masterFolder = MasterFolder(locations: locations, messages: messages)
        self.mode = mode
        self.locations = locations
        self.servers = servers
        self.images = images
        self.check = check
        self.masterFolder = masterFolder
        self.replacement = MasterReplacement(locations: locations, servers: servers, images: images, verifier: verifier,
                                             check: check, masterFolder: masterFolder, messages: messages,
                                             system: system, stop: stop)
        self.runningProfiles = OutdatedRunningProfiles(locations: locations, apps: apps)
        self.messages = messages
        self.system = system
        self.stop = stop
    }

    static func onThisMac(mode: Mode, locations: Locations, output: UpdaterOutput, stop: StopRequest) -> MasterUpdate {
        MasterUpdate(mode: mode, locations: locations, fetcher: HTTPSFetcher(stop: stop),
                     verifier: CodeSignatureVerifier(), tools: ProcessToolRunner(), apps: WorkspaceApps(),
                     system: .onThisMac(stoppingOn: stop), output: output, stop: stop)
    }

    func run() -> Int32 {
        if let reason = reasonNotToStart() {
            messages.output.warning("Stopped: \(reason)")
            return MasterUpdate.refusedToStart
        }
        defer { releaseLock() }
        do {
            switch mode {
            case .checkOnly: try reportWhatARunWouldDo()
            case .update: try updateUnlessAnotherRunDoes()
            }
            return MasterUpdate.succeeded
        } catch let stop as UpdateStop {
            record(stop)
            return MasterUpdate.failed
        } catch let stopped as StopRequested {
            record(.failed("the updater was stopped before it finished (signal \(stopped.signal))."))
            return MasterUpdate.stoppedBySignalBase + stopped.signal
        } catch {
            record(.failed("the updater stopped unexpectedly: \(error.localizedDescription)"))
            return MasterUpdate.failed
        }
    }

    private func reasonNotToStart() -> String? {
        if system.userID == 0 {
            return "do not run this with sudo."
        }
        if !Files.isOwnFolderNotLink(locations.home.resolvingSymlinksInPath()) {
            return "the home folder is not valid."
        }
        if !MasterUpdate.isBuiltForAppleSilicon {
            return "this updater only fetches Brave for Apple Silicon Macs."
        }
        if mode == .update, !hasOwnBaseFolder() {
            return "\(locations.base.path) is a link or is not yours."
        }
        return nil
    }

    private static var isBuiltForAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    private func hasOwnBaseFolder() -> Bool {
        try? FileManager.default.createDirectory(at: locations.base, withIntermediateDirectories: true)
        return Files.isOwnFolderNotLink(locations.base)
    }

    private func reportWhatARunWouldDo() throws {
        messages.say("Check only. Nothing will be changed.")
        let announcement = try askBrave()
        lookAtInstalledBrave()
        guard masterIsOlder(than: announcement) else {
            return finish("Nothing to do. The master is not older than \(announcement.version).")
        }
        messages.say("A run without --check would download \(announcement.address.absoluteString) "
            + "(\(announcement.megabytes) MB), check it and make it the master.")
        messages.say("Check only. Nothing was changed.")
    }

    private func updateUnlessAnotherRunDoes() throws {
        lock = try takeLock()
        guard lock != nil else { return try reportOtherRun() }
        forgetNotesOfEarlierRuns()
        UpdateWorkFolder.discardLeftovers(in: locations, images: images, messages: messages)
        masterFolder.tidyUpAfterInterruptedRuns()
        try update()
    }

    private func update() throws {
        let announcement = try askBrave()
        lookAtInstalledBrave()
        guard masterIsOlder(than: announcement) else {
            return finish("Nothing to do. The master is not older than \(announcement.version).")
        }
        try stop.check()
        let fresh = try replacement.replaceMaster(with: announcement, newerThan: master)
        master = fresh
        sayWhichRunningProfilesAreOlder(than: fresh)
        finish("Updated. The master is now Brave \(fresh).")
    }

    private func takeLock() throws -> UpdaterRunLock? {
        do {
            return try UpdaterRunLock.take(at: locations.updateRunLock)
        } catch {
            throw UpdateStop.failed("the lock could not be taken: \(error.localizedDescription)")
        }
    }

    private func releaseLock() {
        lock?.release()
        lock = nil
    }

    private func reportOtherRun() throws {
        let seconds = Timestamp.wholeSeconds(system.now())
        let busySince = recordedStartOfBusyLock() ?? noteBusyLock(since: seconds)
        guard seconds - busySince <= MasterUpdate.secondsUntilLockSeemsStuck else {
            let since = Timestamp.toTheMinute(Date(timeIntervalSince1970: TimeInterval(busySince)))
            throw UpdateStop.failed("another update run has held the lock since \(since). It seems stuck. "
                + "Restart the Mac if this message comes back.")
        }
        messages.say("Another update run is in progress. Nothing was done.")
    }

    private func recordedStartOfBusyLock() -> Int? {
        let seconds = SecondsText.value(Files.firstLine(of: locations.updateBusySince) ?? "")
        return seconds > 0 ? seconds : nil
    }

    private func noteBusyLock(since seconds: Int) -> Int {
        try? Files.write("\(seconds)\n", to: locations.updateBusySince)
        return seconds
    }

    private func forgetNotesOfEarlierRuns() {
        try? FileManager.default.removeItem(at: locations.updateBusySince)
        try? FileManager.default.removeItem(at: locations.reopenMessageOfBashUpdater)
    }

    private func askBrave() throws -> Announcement {
        try stop.check()
        latest = try servers.latestVersion()
        try stop.check()
        let announcement = try servers.announcement(of: latest)
        messages.say("Latest stable Brave for Apple Silicon: \(latest) (build \(announcement.build)).")
        return announcement
    }

    private func lookAtInstalledBrave() {
        master = checkedMaster()
        messages.say(installedBraveSummary)
    }

    private func checkedMaster() -> BraveVersion? {
        guard masterFolder.holdsAMaster else {
            messages.say("Master: none yet.")
            return nil
        }
        switch check.verdict(on: locations.masterApp, as: .installedMaster) {
        case .genuine(let version):
            messages.say("Master: \(version). It passes every check.")
            return version
        case .refused(let failedChecks):
            messages.say("Master: present, but it fails these checks: \(failedChecks). It will be replaced.")
            return nil
        }
    }

    private var installedBraveSummary: String {
        guard Files.isFolder(locations.installedBrave) else {
            return "Brave in /Applications: not installed. That is fine."
        }
        guard let version = BraveVersion.ofApp(at: locations.installedBrave) else {
            return "Brave in /Applications: present, but its version cannot be read. It is ignored."
        }
        return "Brave in /Applications: \(version). It plays no part in this decision."
    }

    private func masterIsOlder(than announcement: Announcement) -> Bool {
        guard let master else { return true }
        return Version.isNewer(Version(announcement.version), than: Version(master.announcedAs))
    }

    private func sayWhichRunningProfilesAreOlder(than fresh: BraveVersion) {
        let names = runningProfiles.names(runningOlderThan: fresh)
        guard !names.isEmpty else { return }
        messages.say("Brave \(fresh.announcedAs) is ready. Still running the old version: "
            + "\(names.joined(separator: ", ")). Quit and reopen each of these profiles to apply it.")
    }

    private func finish(_ summary: String) {
        messages.say(summary)
        writeStatus(.ok, summary)
    }

    private func record(_ stop: UpdateStop) {
        switch stop.result {
        case .network:
            messages.say("Could not reach Brave: \(stop.reason)")
            writeStatus(.network, "could not reach Brave: \(stop.reason)")
        case .failed, .ok:
            messages.say("Failed: \(stop.reason)")
            writeStatus(.failed, stop.reason)
        }
    }

    private func writeStatus(_ result: UpdateStatus.Result, _ message: String) {
        guard mode == .update else { return }
        let status = UpdateStatus.read(from: locations.updateStatus).recording(
            result, message, at: system.now(), latestVersion: latest, masterVersion: master?.description ?? "")
        if !status.replace(locations.updateStatus) {
            messages.warn("Warning: the status file could not be written: \(locations.updateStatus.path)")
        }
    }
}
