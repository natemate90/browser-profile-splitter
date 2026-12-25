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
    private let browser: Browser
    private let mode: Mode
    private let locations: Locations
    private let apps: Apps
    private let copyUpdater: CopyUpdater
    private let googleUpdater: GoogleUpdater
    private let dailyJobService: DailyJobService
    private let board: NoticeBoard
    private let log: LogFile
    private let now: Date

    init(profile: ProfileName, mode: Mode, mac: Mac) {
        let log = LogFile(mac.locations.launcherLog)
        self.profile = profile
        self.browser = mac.locations.browser(of: profile)
        self.mode = mode
        self.locations = mac.locations
        self.apps = mac.apps
        self.copyUpdater = mac.copyUpdater
        self.googleUpdater = mac.googleUpdater
        self.dailyJobService = mac.dailyJobService
        self.board = NoticeBoard(locations: mac.locations, log: log)
        self.log = log
        self.now = mac.now()
    }

    static func onThisMac(executable: URL?, mode: Mode) throws -> Launch {
        let mac = Mac.real
        try mac.ordinaryUser.require()
        guard let executable else { throw Problem("the launcher has no profile name.") }
        return Launch(profile: try ProfileName.ofLauncher(executable: executable), mode: mode, mac: mac)
    }

    func run() throws -> [Notice] {
        try requireInstalledProfile()
        let sources = CopySource.newestFirst(of: browser, in: locations)
        let current = Version.ofApp(at: copy)
        if apps.isRunning(copy) {
            return try attendRunningProfile(on: current, newest: sources.first?.version)
        }
        let copyIsInUse = apps.isInUse(copy)
        switch mode {
        case .refreshCopyOnly:
            guard !copyIsInUse else { throw quitFirst }
            try CopyRefresh(locations: locations, copyUpdater: copyUpdater)
                .replaceCopy(of: profile, withNewestOf: sources, at: now)
            return []
        case .startProfile:
            if copyIsInUse { log.record("Another process runs from the app copy of \(quotedName). Starting it as it is.") }
            return try startProfile(updatingFrom: sources, replacing: current, copyIsInUse: copyIsInUse)
        }
    }

    private var copy: URL { locations.appCopy(of: profile, browser: browser) }
    private var data: URL { locations.data(of: profile) }
    private var quotedName: String { "\"\(profile.text)\"" }
    private var title: String { browser.title(of: profile) }
    private var quitFirst: Problem { Problem("quit \(title) first, so its app copy can be replaced.") }

    private func requireInstalledProfile() throws {
        guard Files.isFolder(copy) else {
            throw Problem("the \(browser.name) copy for \(quotedName) is missing. Add the profile again.")
        }
        guard Files.isOwnFolderNotLink(data) else {
            throw Problem("the data folder for \(quotedName) is missing or is not yours.")
        }
    }

    private func attendRunningProfile(on running: Version?, newest: Version?) throws -> [Notice] {
        guard mode == .startProfile else { throw quitFirst }
        if apps.hasOtherProcesses(startedFrom: copy) {
            try start()
        } else {
            try bringToFront()
        }
        return [restartNotice(running: running, newest: newest)].compactMap { $0 } + watchUpdates()
    }

    private func bringToFront() throws {
        do {
            try apps.bringToFront(copy)
        } catch {
            throw Problem("\(title) could not be brought to the front: \(error.localizedDescription)")
        }
    }

    private func startProfile(updatingFrom sources: [CopySource], replacing current: Version?,
                              copyIsInUse: Bool) throws -> [Notice] {
        let newer = copyIsInUse ? [] : sources.filter { Version.isNewer($0.version, than: current) }
        let update = newer.isEmpty ? nil : copyUpdater.replaceCopy(of: profile, withFirstUsableOf: newer, at: now)
        logWhatStarts(after: update)
        let iconNotSet = update != .replaced && !copyIsInUse ? restoreLostIcon() : nil
        let updaterLeftAlone = update == .replaced ? nil : pointGoogleUpdaterAtInstalledChrome()
        try start()
        let failure = update == .failed ? copyUpdateFailed(to: newer.first?.version, stayingOn: current) : nil
        return [failure, iconNotSet, updaterLeftAlone].compactMap { $0 } + watchUpdates()
    }

    private func logWhatStarts(after update: CopyUpdater.Outcome?) {
        switch update {
        case .failed:
            log.record("No \(browser.name) app could be used to update \(quotedName). Starting the old copy.")
        case .anotherUpdateRuns:
            log.record("Another update is running. Starting \(quotedName) as it is.")
        case .replaced, nil:
            break
        }
    }

    private func restoreLostIcon() -> Notice? {
        switch copyUpdater.setStoredIcon(of: profile, onlyIfLost: true, at: now) {
        case .failed:
            let text = "The icon of \(title) could not be set again. Details: \(locations.launcherLog.path)"
            return oncePerDay(DailyNotice(text: text, stampName: "icon-\(profile.text)", identity: text))
        case .anotherUpdateRuns:
            log.record("Another update is running. The lost icon of \(quotedName) is not set again at this start.")
            return nil
        case .set, .noCopy, .noPictureStored, .iconIsPresent, .copyIsInUse:
            return nil
        }
    }

    private func start() throws {
        do {
            try apps.startNewInstance(of: copy, arguments: ["--user-data-dir=\(data.path)"] + browser.extraStartArguments)
        } catch {
            throw Problem("\(title) could not be started: \(error.localizedDescription)")
        }
    }

    private func pointGoogleUpdaterAtInstalledChrome() -> Notice? {
        guard browser == .chrome else { return nil }
        let outcome = googleUpdater.pointAtInstalledChrome()
        log.record(outcome.sentence)
        guard case .leftAlone(let reason) = outcome else { return nil }
        let text = "\(reason) The Google Chrome in /Applications may miss updates. Details: \(locations.launcherLog.path)"
        return oncePerDay(DailyNotice(text: text, stampName: "google-updater", identity: text))
    }

    private func copyUpdateFailed(to newest: Version?, stayingOn current: Version?) -> Notice? {
        let text = "\(title) could not be updated to \(readable(newest)). "
            + "It started on version \(readable(current)). Details: \(locations.launcherLog.path)"
        return oncePerDay(DailyNotice(text: text, stampName: "copy-\(profile.text)", identity: text))
    }

    private func restartNotice(running: Version?, newest: Version?) -> Notice? {
        guard let running, let newest, newest > running else { return nil }
        let text = "\(title) is still running version \(running). Version \(newest) is ready. "
            + "Quit \(title) and open it again to apply it."
        return board.noticeUnlessAnnounced(text, about: newest, readyFor: profile)
    }

    private func watchUpdates() -> [Notice] {
        guard browser == .brave else { return [] }
        let advice = UpdateWatch(locations: locations, now: now).advice
        let failedRequest = advice.shortestPauseBetweenUpdaterStarts.flatMap(askUpdaterToCheck)
        return [advice.problem, failedRequest].compactMap { $0 }.compactMap(oncePerDay)
    }

    private func askUpdaterToCheck(unlessAskedWithin pause: Int) -> DailyNotice? {
        guard board.recordUpdaterStart(unlessWithin: pause, at: now) else { return nil }
        do {
            try dailyJobService.askToCheckNow()
            log.record("Asked the daily updater to check now.")
            return nil
        } catch {
            log.record("The daily updater could not be asked to check now: \(error.localizedDescription)")
            return updaterDidNotAnswer
        }
    }

    private var updaterDidNotAnswer: DailyNotice {
        let text = "The daily Brave updater could not be asked to check for updates. "
            + "Turn the daily check off and on again. Details: \(locations.launcherLog.path)"
        return DailyNotice(text: text, stampName: "updater-start", identity: text)
    }

    private func oncePerDay(_ notice: DailyNotice) -> Notice? {
        board.noticeUnlessShownToday(notice, at: now)
    }

    private func readable(_ version: Version?) -> String {
        version?.description ?? "an unknown version"
    }
}
