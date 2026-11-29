import Foundation

struct Launch {
    enum Mode {
        case startProfile
        case refreshCopyOnly

        init(arguments: [String]) {
            self = arguments.dropFirst().first == "--refresh" ? .refreshCopyOnly : .startProfile
        }
    }

    private let profile: ProfileName
    private let mode: Mode
    private let locations: Locations
    private let apps: Apps
    private let copyUpdater: CopyUpdater
    private let updaterAgent: UpdaterAgent
    private let board: NoticeBoard
    private let log: LogFile
    private let now: Date

    init(profile: ProfileName, mode: Mode, locations: Locations, verifier: SignatureVerifier,
         icons: IconApplier, apps: Apps, tools: ToolRunner, now: Date = Date()) {
        let log = LogFile(locations.launcherLog)
        self.profile = profile
        self.mode = mode
        self.locations = locations
        self.apps = apps
        self.copyUpdater = CopyUpdater(locations: locations, bundleCheck: BraveBundleCheck(verifier: verifier),
                                       icons: icons, log: log)
        self.updaterAgent = UpdaterAgent(tools: tools)
        self.board = NoticeBoard(locations: locations, log: log)
        self.log = log
        self.now = now
    }

    static func onThisMac(executable: URL?, mode: Mode, locations: Locations) throws -> Launch {
        guard getuid() != 0 else { throw Problem("do not run this with sudo.") }
        guard let executable else { throw Problem("the launcher has no profile name.") }
        return Launch(profile: try ProfileName.ofLauncher(executable: executable), mode: mode, locations: locations,
                      verifier: CodeSignatureVerifier(), icons: WorkspaceIconApplier(), apps: WorkspaceApps(),
                      tools: ProcessToolRunner())
    }

    func run() throws -> [Notice] {
        try requireInstalledProfile()
        let sources = CopySource.newestFirst(in: locations)
        let current = Version.ofApp(at: copy)
        if apps.isRunning(copy) {
            return try attendRunningProfile(on: current, newest: sources.first?.version)
        }
        switch mode {
        case .refreshCopyOnly:
            try refreshCopy(from: sources, replacing: current)
            return []
        case .startProfile:
            return try startProfile(updatingFrom: sources, replacing: current)
        }
    }

    private var copy: URL { locations.appCopy(of: profile) }
    private var data: URL { locations.data(of: profile) }
    private var quotedName: String { "\"\(profile.text)\"" }

    private func requireInstalledProfile() throws {
        guard Files.isFolder(copy) else {
            throw Problem("the Brave copy for \(quotedName) is missing. Run the installer again.")
        }
        guard Files.isOwnFolderNotLink(data) else {
            throw Problem("the data folder for \(quotedName) is missing or is not yours.")
        }
    }

    private func attendRunningProfile(on running: Version?, newest: Version?) throws -> [Notice] {
        guard mode == .startProfile else {
            throw Problem("quit Brave \(profile.text) first, so its app copy can be replaced.")
        }
        do {
            try apps.bringToFront(copy)
        } catch {
            throw Problem("Brave \(profile.text) could not be brought to the front: \(error.localizedDescription)")
        }
        return [restartNotice(running: running, newest: newest)].compactMap { $0 } + watchUpdates()
    }

    private func refreshCopy(from sources: [CopySource], replacing current: Version?) throws {
        guard !sources.isEmpty else {
            throw Problem("there is no Brave app to copy from. Run brave-profile-update.sh first.")
        }
        let notOlder = sources.filter { !Version.isNewer(current, than: $0.version) }
        guard !notOlder.isEmpty else {
            throw Problem("every Brave app to copy from is older than the app copy of \(quotedName).")
        }
        switch copyUpdater.replaceCopy(of: profile, withFirstUsableOf: notOlder, at: now) {
        case .replaced:
            return
        case .anotherUpdateRuns:
            throw Problem("another update is running. Try again in a moment.")
        case .failed:
            throw Problem("the app copy of \(quotedName) could not be replaced. See \(locations.launcherLog.path).")
        }
    }

    private func startProfile(updatingFrom sources: [CopySource], replacing current: Version?) throws -> [Notice] {
        let newer = sources.filter { Version.isNewer($0.version, than: current) }
        let update = newer.isEmpty ? nil : copyUpdater.replaceCopy(of: profile, withFirstUsableOf: newer, at: now)
        logWhatStarts(after: update)
        try start()
        let failure = update == .failed ? copyUpdateFailed(to: newer.first?.version, stayingOn: current) : nil
        return [failure].compactMap { $0 } + watchUpdates()
    }

    private func logWhatStarts(after update: CopyUpdater.Outcome?) {
        switch update {
        case .failed:
            log.record("No Brave app could be used to update \(quotedName). Starting the old copy.")
        case .anotherUpdateRuns:
            log.record("Another update is running. Starting \(quotedName) as it is.")
        case .replaced, nil:
            break
        }
    }

    private func start() throws {
        do {
            try apps.startNewInstance(of: copy, arguments: ["--user-data-dir=\(data.path)"])
        } catch {
            throw Problem("Brave \(profile.text) could not be started: \(error.localizedDescription)")
        }
    }

    private func copyUpdateFailed(to newest: Version?, stayingOn current: Version?) -> Notice? {
        let text = "Brave \(profile.text) could not be updated to \(readable(newest)). "
            + "It started on version \(readable(current)). Details: \(locations.launcherLog.path)"
        return oncePerDay(DailyNotice(text: text, stampName: "copy-\(profile.text)", identity: text))
    }

    private func restartNotice(running: Version?, newest: Version?) -> Notice? {
        guard let running, let newest, newest > running else { return nil }
        let text = "Brave \(profile.text) is still running version \(running). Version \(newest) is ready. "
            + "Quit Brave \(profile.text) and open it again to apply it."
        return board.noticeUnlessAnnounced(text, about: newest, readyFor: profile)
    }

    private func watchUpdates() -> [Notice] {
        let advice = UpdateWatch(locations: locations, now: now).advice
        let failedRequest = advice.shortestPauseBetweenUpdaterStarts.flatMap(askUpdaterToCheck)
        return [advice.problem, failedRequest].compactMap { $0 }.compactMap(oncePerDay)
    }

    private func askUpdaterToCheck(unlessAskedWithin pause: Int) -> DailyNotice? {
        guard board.recordUpdaterStart(unlessWithin: pause, at: now) else { return nil }
        do {
            try updaterAgent.askToCheckNow()
            log.record("Asked the daily updater to check now.")
            return nil
        } catch {
            log.record("The daily updater could not be asked to check now: \(error.localizedDescription)")
            return updaterDidNotAnswer
        }
    }

    private var updaterDidNotAnswer: DailyNotice {
        let text = "The daily Brave updater could not be asked to check for updates. "
            + "Run brave-profile-update-install.sh again. Details: \(locations.launcherLog.path)"
        return DailyNotice(text: text, stampName: "updater-start", identity: text)
    }

    private func oncePerDay(_ notice: DailyNotice) -> Notice? {
        board.noticeUnlessShownToday(notice, at: now)
    }

    private func readable(_ version: Version?) -> String {
        version?.description ?? "an unknown version"
    }
}
