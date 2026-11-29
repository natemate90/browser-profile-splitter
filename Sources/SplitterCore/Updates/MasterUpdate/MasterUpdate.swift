import Foundation

final class MasterUpdate {
    enum Mode {
        case update
        case checkOnly
    }

    static let secondsUntilLockSeemsStuck = 7_200

    private let mode: Mode
    private let locations: Locations
    private let servers: BraveServers
    private let images: DiskImages
    private let check: MasterCheck
    private let masterFolder: MasterFolder
    private let replacement: MasterReplacement
    private let runningProfiles: OutdatedRunningProfiles
    private let messages: UpdaterMessages
    private let mac: Mac
    private let stop: StopRequest

    private var lock: UpdaterRunLock?
    private var latest = ""
    private var master: BraveVersion?

    init(mode: Mode, mac: Mac, output: Output, stop: StopRequest) {
        let locations = mac.locations
        let log = LogFile(locations.updateLog, startingAfreshAbove: UpdaterMessages.largestLogSize)
        let messages = UpdaterMessages(output: output, log: mode == .update ? log : nil, now: mac.now)
        let retries = Retries(pause: { try mac.wait(TimeInterval($0), stop) })
        let servers = BraveServers(fetcher: mac.fetcher(stop), retries: retries, messages: messages)
        let images = DiskImages(tools: mac.tools)
        let check = MasterCheck(verifier: mac.verifier, gatekeeper: Gatekeeper(tools: mac.tools), messages: messages)
        let masterFolder = MasterFolder(locations: locations, messages: messages)
        self.mode = mode
        self.locations = locations
        self.servers = servers
        self.images = images
        self.check = check
        self.masterFolder = masterFolder
        self.replacement = MasterReplacement(locations: locations, servers: servers, images: images,
                                             verifier: mac.verifier, check: check, masterFolder: masterFolder,
                                             messages: messages, freeBytes: mac.freeBytes, stop: stop)
        self.runningProfiles = OutdatedRunningProfiles(locations: locations, apps: mac.apps)
        self.messages = messages
        self.mac = mac
        self.stop = stop
    }

    func run() -> UpdateOutcome {
        if let reason = reasonNotToStart() {
            messages.output.warning("Stopped: \(reason)")
            return .failed(.refusedToStart(reason))
        }
        defer { releaseLock() }
        do {
            switch mode {
            case .checkOnly: return try reportWhatARunWouldDo()
            case .update: return try updateUnlessAnotherRunDoes()
            }
        } catch let stop as UpdateStop {
            record(stop)
            return .failed(stop.result == .network ? .couldNotReachBrave(stop.reason) : .failed(stop.reason))
        } catch is StopRequested {
            record(.failed("the updater was stopped before it finished."))
            return .failed(.stopped)
        } catch {
            let reason = "the updater stopped unexpectedly: \(error.localizedDescription)"
            record(.failed(reason))
            return .failed(.failed(reason))
        }
    }

    private func reasonNotToStart() -> String? {
        if mac.userID == 0 {
            return "this must not run as root."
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
        try? Files.makeFolder(locations.base)
        return Files.isOwnFolderNotLink(locations.base)
    }

    private func reportWhatARunWouldDo() throws -> UpdateOutcome {
        messages.say("Check only. Nothing will be changed.")
        let announcement = try askBrave()
        lookAtInstalledBrave()
        guard masterIsOlder(than: announcement) else {
            return nothingToDo(after: announcement)
        }
        messages.say("An update would download \(announcement.address.absoluteString) "
            + "(\(announcement.megabytes) MB), check it and make it the master.")
        messages.say("Check only. Nothing was changed.")
        return .updateAvailable(version: announcement.version)
    }

    private func updateUnlessAnotherRunDoes() throws -> UpdateOutcome {
        lock = try takeLock()
        guard lock != nil else { return try reportOtherRun() }
        forgetNotesOfEarlierRuns()
        UpdateWorkFolder.discardLeftovers(in: locations, images: images, messages: messages)
        masterFolder.tidyUpAfterInterruptedRuns()
        return try update()
    }

    private func update() throws -> UpdateOutcome {
        let announcement = try askBrave()
        lookAtInstalledBrave()
        guard masterIsOlder(than: announcement) else {
            return nothingToDo(after: announcement)
        }
        try stop.check()
        let fresh = try replacement.replaceMaster(with: announcement, newerThan: master)
        master = fresh
        sayWhichRunningProfilesAreOlder(than: fresh)
        finish("Updated. The master is now Brave \(fresh).")
        return .updated(to: fresh.description)
    }

    private func nothingToDo(after announcement: Announcement) -> UpdateOutcome {
        finish("Nothing to do. The master is not older than \(announcement.version).")
        return .nothingToDo(master: master?.description)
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

    private func reportOtherRun() throws -> UpdateOutcome {
        let seconds = Timestamp.wholeSeconds(mac.now())
        let busySince = recordedStartOfBusyLock() ?? noteBusyLock(since: seconds)
        guard seconds - busySince <= MasterUpdate.secondsUntilLockSeemsStuck else {
            let since = Timestamp.toTheMinute(Date(timeIntervalSince1970: TimeInterval(busySince)))
            throw UpdateStop.failed("another update run has held the lock since \(since). It seems stuck. "
                + "Restart the Mac if this message comes back.")
        }
        messages.say("Another update run is in progress. Nothing was done.")
        return .anotherRunIsInProgress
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
            result, message, at: mac.now(), latestVersion: latest, masterVersion: master?.description ?? "")
        if !status.replace(locations.updateStatus) {
            messages.warn("Warning: the status file could not be written: \(locations.updateStatus.path)")
        }
    }
}
