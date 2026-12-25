import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct LaunchTests {
    let home: TestHome
    let work: ProfileName
    let apps = RecordingApps()
    let tools = RecordingTools()
    let icons: RecordingIcons

    init() throws {
        home = try TestHome()
        work = try #require(ProfileName("Work"))
        icons = RecordingIcons(watching: home.locations.appCopy(of: work))
        try home.installProfile(work, version: "158.1.100.59")
    }

    private var copy: URL { home.locations.appCopy(of: work) }
    private var startArgument: String { "--user-data-dir=\(home.locations.data(of: work).path)" }
    private var kickstart: RecordingTools.Call {
        RecordingTools.Call(tool: URL(fileURLWithPath: "/bin/launchctl"),
                            arguments: ["kickstart", "gui/\(getuid())/local.brave-profiles.update"])
    }

    private func launchAndShow(_ mode: Launch.Mode = .startProfile, after seconds: TimeInterval = 0) throws -> [String] {
        var mac = home.mac
        mac.icons = icons
        mac.apps = apps
        mac.tools = tools
        mac.now = { [home] in home.now.addingTimeInterval(seconds) }
        let notices = try Launch(profile: work, mode: mode, mac: mac).run()
        let board = NoticeBoard(locations: home.locations, log: LogFile(home.locations.launcherLog))
        notices.compactMap(\.stampToWriteWhenShown).forEach { board.record($0) }
        return notices.map(\.text)
    }

    private func stopMessage(_ mode: Launch.Mode = .startProfile) -> String? {
        do {
            _ = try launchAndShow(mode)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func makeMaster(_ version: String, team: String = Brave.teamIdentifier) throws {
        try home.makeApp(at: home.locations.masterApp, version: version, team: team)
    }

    private func makeInstalledBrave(_ version: String) throws {
        try home.makeApp(at: home.locations.installedBrave, version: version)
    }

    private func storePicture() throws {
        try home.write("picture", to: home.locations.icon(of: work))
    }

    @Test func startsTheProfileWhenThereIsNothingToCopyFrom() throws {
        defer { home.remove() }
        #expect(try launchAndShow().isEmpty)
        #expect(apps.starts.map(\.app) == [copy])
        #expect(apps.starts.first?.arguments == [startArgument, "--disable-brave-update"])
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(tools.calls.isEmpty)
    }

    @Test func updatesTheCopyFromANewerMaster() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(apps.starts.first?.arguments == [startArgument, "--disable-brave-update"])
        #expect(home.launcherLog.contains("Updating \"Work\" from 158.1.100.59 to 159.1.101.5, taken from \(home.locations.masterApp.path)."))
        #expect(home.launcherLog.contains("Update of \"Work\" finished."))
    }

    @Test func updatesFromTheInstalledBraveWhenItIsNewerThanTheMaster() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        try makeInstalledBrave("159.1.101.9")
        _ = try launchAndShow()
        #expect(home.copyVersion(of: work) == "159.1.101.9")
    }

    @Test func usesTheOtherSourceWhenTheNewestFailsItsCheck() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.9", team: "EVILTEAM99")
        try makeInstalledBrave("159.1.101.5")
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(apps.starts.count == 1)
    }

    @Test func neverCopiesFromAnInstalledBraveThatIsALink() throws {
        defer { home.remove() }
        let real = home.root.appendingPathComponent("Real.app", isDirectory: true)
        try home.makeApp(at: real, version: "159.1.101.9")
        try FileManager.default.createDirectory(at: home.locations.systemApplications, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: home.locations.installedBrave, withDestinationURL: real)
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(apps.starts.count == 1)
    }

    @Test func startsTheOldCopyAndSaysSoWhenEverySourceFailsItsCheck() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.9", team: "EVILTEAM99")
        let notices = try launchAndShow()
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(apps.starts.count == 1)
        #expect(notices == ["Brave Work could not be updated to 159.1.101.9. It started on version 158.1.100.59. "
                + "Details: \(home.locations.launcherLog.path)"])
        #expect(home.launcherLog.contains("failed: the fake signature is not from Brave."))
        #expect(home.launcherLog.contains("No Brave app could be used to update \"Work\". Starting the old copy."))
        #expect(try launchAndShow(after: 3_600).isEmpty)
        #expect(try launchAndShow(after: 90_000).count == 1)
    }

    @Test func neverMovesTheCopyToAnOlderVersion() throws {
        defer { home.remove() }
        try makeMaster("157.1.99.1")
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(apps.starts.count == 1)
        #expect(stopMessage(.refreshCopyOnly) == "every Brave app to copy from is older than the app copy of \"Work\".")
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(!home.launcherLog.contains("Starting"))
    }

    @Test func startsTheCopyAsItIsWhileAnotherUpdateRuns() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        try FileManager.default.createDirectory(at: home.locations.profileCopyLock, withIntermediateDirectories: false)
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(apps.starts.count == 1)
        #expect(home.launcherLog.contains("Another update is running. Starting \"Work\" as it is."))
    }

    @Test func setsTheStoredIconOnACopyThatLostItAndOnlyOnce() throws {
        defer { home.remove() }
        try storePicture()
        #expect(try launchAndShow().isEmpty)
        #expect(icons.calls.map(\.target) == [home.incomingCopy(of: work)])
        #expect(icons.calls.map(\.picture) == [home.locations.icon(of: work)])
        #expect(icons.hasIcon(copy) && home.copyVersion(of: work) == "158.1.100.59")
        #expect(home.launcherLog.contains("Replaced the app copy of \"Work\" with a copy of itself that carries the stored icon."))
        #expect(!home.exists(home.locations.profileCopyLock))
        #expect(apps.starts.count == 1)
        _ = try launchAndShow()
        #expect(icons.calls.count == 1 && apps.starts.count == 2)
    }

    @Test func leavesACopyThatHasItsIconAlone() throws {
        defer { home.remove() }
        try storePicture()
        try icons.giveIcon(to: copy)
        #expect(try launchAndShow().isEmpty)
        #expect(icons.calls.isEmpty && apps.starts.count == 1)
        #expect(!home.launcherLog.contains("Replaced the app copy"))
    }

    @Test func setsNoIconWhenNoPictureIsStored() throws {
        defer { home.remove() }
        #expect(try launchAndShow().isEmpty)
        #expect(icons.calls.isEmpty && apps.starts.count == 1)
    }

    @Test func leavesALostIconAloneWhileTheCopyIsInUse() throws {
        defer { home.remove() }
        try storePicture()
        apps.inUseByOtherProcesses = [copy]
        _ = try launchAndShow()
        #expect(icons.calls.isEmpty && apps.starts.count == 1)
        apps.inUseByOtherProcesses = []
        apps.running = [copy]
        _ = try launchAndShow()
        #expect(icons.calls.isEmpty && apps.broughtToFront == [copy])
    }

    @Test func leavesALostIconAloneWhileAnotherUpdateRuns() throws {
        defer { home.remove() }
        try storePicture()
        try FileManager.default.createDirectory(at: home.locations.profileCopyLock, withIntermediateDirectories: false)
        #expect(try launchAndShow().isEmpty)
        #expect(icons.calls.isEmpty && apps.starts.count == 1)
        #expect(home.launcherLog.contains("The lost icon of \"Work\" is not set again at this start."))
    }

    @Test func aLostIconThatCannotBeSetAgainIsShownOnceADayAndTheProfileStillStarts() throws {
        defer { home.remove() }
        try storePicture()
        icons.refuses = true
        #expect(try launchAndShow()
            == ["The icon of Brave Work could not be set again. Details: \(home.locations.launcherLog.path)"])
        #expect(apps.starts.count == 1 && home.copyVersion(of: work) == "158.1.100.59" && !icons.hasIcon(copy))
        #expect(home.launcherLog.contains("Could not set the stored icon on \"Work\" again: the fake icon was refused."))
        #expect(try launchAndShow(after: 3_600).isEmpty && apps.starts.count == 2)
        #expect(try launchAndShow(after: 90_000).count == 1)
    }

    @Test func aStartThatReplacedTheCopyDoesNotTryTheIconAgain() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        try storePicture()
        icons.refuses = true
        #expect(try launchAndShow().isEmpty)
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(icons.calls.map(\.target) == [home.incomingCopy(of: work)])
    }

    @Test func setsALostIconAgainWhenTheUpdateFailed() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.9", team: "EVILTEAM99")
        try storePicture()
        #expect(try launchAndShow().count == 1)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(icons.calls.map(\.target) == [home.incomingCopy(of: work)] && icons.hasIcon(copy))
    }

    @Test func bringsARunningProfileForwardAndAsksOnceForARestart() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        apps.running = [copy]
        let notices = try launchAndShow()
        #expect(apps.broughtToFront == [copy])
        #expect(apps.starts.isEmpty)
        #expect(notices == ["Brave Work is still running version 158.1.100.59. Version 159.1.101.5 is ready. "
                + "Quit Brave Work and open it again to apply it."])
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(try launchAndShow().isEmpty)
        try makeMaster("159.1.102.1")
        #expect(try launchAndShow().count == 1)
    }

    @Test func startsTheProfileAsItIsWhileAnotherProcessRunsFromItsCopy() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        apps.inUseByOtherProcesses = [copy]
        #expect(try launchAndShow().isEmpty)
        #expect(apps.broughtToFront.isEmpty)
        #expect(apps.starts.map(\.app) == [copy])
        #expect(apps.starts.first?.arguments == [startArgument, "--disable-brave-update"])
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(home.launcherLog.contains("Another process runs from the app copy of \"Work\". Starting it as it is."))
    }

    @Test func refreshStopsWhileAnotherProcessRunsFromTheCopy() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        apps.inUseByOtherProcesses = [copy]
        #expect(stopMessage(.refreshCopyOnly) == "quit Brave Work first, so its app copy can be replaced.")
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(apps.starts.isEmpty)
    }

    @Test func startsARunningProfileAgainInsteadOfBringingItForwardWhileAnotherProcessRunsFromItsCopy() throws {
        defer { home.remove() }
        apps.running = [copy]
        apps.inUseByOtherProcesses = [copy]
        #expect(try launchAndShow().isEmpty)
        #expect(apps.broughtToFront.isEmpty)
        #expect(apps.starts.map(\.app) == [copy])
        #expect(apps.starts.first?.arguments == [startArgument, "--disable-brave-update"])
    }

    @Test func refreshReplacesTheCopyWithoutStartingIt() throws {
        defer { home.remove() }
        try makeMaster("158.1.100.59")
        try home.write("old", to: copy.appendingPathComponent("Contents/marker"))
        #expect(try launchAndShow(.refreshCopyOnly).isEmpty)
        #expect(!home.exists(copy.appendingPathComponent("Contents/marker")))
        #expect(apps.starts.isEmpty)
    }

    @Test func refreshStopsWhileTheProfileRuns() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        apps.running = [copy]
        #expect(stopMessage(.refreshCopyOnly) == "quit Brave Work first, so its app copy can be replaced.")
        #expect(apps.broughtToFront.isEmpty)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
    }

    @Test func refreshStopsWhenThereIsNothingToCopyFrom() {
        defer { home.remove() }
        #expect(stopMessage(.refreshCopyOnly) == "there is no Brave app to copy from. Fetch Brave with an update first.")
    }

    @Test func refreshStopsWhenEverySourceFailsItsCheck() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5", team: "EVILTEAM99")
        #expect(stopMessage(.refreshCopyOnly)
            == "the app copy of \"Work\" could not be replaced. See \(home.locations.launcherLog.path).")
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(!home.launcherLog.contains("Starting"))
    }

    @Test func refreshStopsWhileAnotherUpdateRuns() throws {
        defer { home.remove() }
        try makeMaster("159.1.101.5")
        try FileManager.default.createDirectory(at: home.locations.profileCopyLock, withIntermediateDirectories: false)
        #expect(stopMessage(.refreshCopyOnly) == "another update is running. Try again in a moment.")
    }

    @Test func stopsWhenTheCopyIsMissing() throws {
        defer { home.remove() }
        try FileManager.default.removeItem(at: copy)
        #expect(stopMessage() == "the Brave copy for \"Work\" is missing. Add the profile again.")
        #expect(apps.starts.isEmpty)
    }

    @Test func stopsWhenTheDataFolderIsMissingOrALink() throws {
        defer { home.remove() }
        let data = home.locations.data(of: work)
        try FileManager.default.removeItem(at: data)
        #expect(stopMessage() == "the data folder for \"Work\" is missing or is not yours.")
        try FileManager.default.createSymbolicLink(at: data, withDestinationURL: home.root)
        #expect(stopMessage() == "the data folder for \"Work\" is missing or is not yours.")
        #expect(apps.starts.isEmpty)
    }

    @Test func stopsWhenBraveCannotBeStarted() {
        defer { home.remove() }
        apps.refusesToStart = true
        #expect(stopMessage()?.hasPrefix("Brave Work could not be started:") == true)
    }

    @Test func saysOncePerDayThatTheLastUpdateFailed() throws {
        defer { home.remove() }
        try home.writeStatus(result: "failed", checkAge: 60, successAge: 60,
                             error: "the downloaded Brave was refused. Failed checks: team id.")
        let notices = try launchAndShow()
        #expect(notices == ["The last Brave update failed: the downloaded Brave was refused. Failed checks: team id. "
                + "Brave keeps working on the version it has. Details: \(home.locations.updateLog.path)"])
        #expect(apps.starts.count == 1)
        #expect(try launchAndShow(after: 60).isEmpty)
        #expect(try launchAndShow(after: 86_399).isEmpty)
        #expect(try launchAndShow(after: 86_400).count == 1)
    }

    @Test func saysWhenNoCheckSucceededForThreeDays() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 300_000, error: "")
        #expect(try launchAndShow() == ["No Brave update check has succeeded since 2026-11-20 10:00:00. "
                + "Brave may be out of date. Details: \(home.locations.updateLog.path)"])
    }

    @Test func addsTheLastNetworkReasonAfterThreeDays() throws {
        defer { home.remove() }
        try home.writeStatus(result: "network", checkAge: 1_200, successAge: 300_000,
                             error: "could not reach Brave: no connection could be made.")
        let notices = try launchAndShow()
        #expect(notices.count == 1)
        #expect(notices.first?.contains("No Brave update check has succeeded since 2026-11-20 10:00:00") == true)
        #expect(notices.first?.contains("Last reason: could not reach Brave: no connection could be made.") == true)
    }

    @Test func staysQuietWhenAllIsWell() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 60, error: "")
        #expect(try launchAndShow().isEmpty)
        #expect(tools.calls.isEmpty)
    }

    @Test func asksTheDailyUpdaterWhenTheLastCheckIsOlderThanADay() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 90_000, successAge: 90_000, error: "")
        #expect(try launchAndShow().isEmpty)
        #expect(apps.starts.count == 1)
        #expect(tools.calls == [kickstart])
        #expect(home.launcherLog.contains("Asked the daily updater to check now."))
        _ = try launchAndShow(after: 3_599)
        #expect(tools.calls.count == 1)
        _ = try launchAndShow(after: 3_600)
        #expect(tools.calls == [kickstart, kickstart])
    }

    @Test func saysOncePerDayWhenTheDailyUpdaterCannotBeAsked() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 90_000, successAge: 90_000, error: "")
        tools.result = ToolResult(exitStatus: 113, output: "Could not find service.\n")
        #expect(try launchAndShow() == ["The daily Brave updater could not be asked to check for updates. "
                + "Turn the daily check off and on again. Details: \(home.locations.launcherLog.path)"])
        #expect(apps.starts.count == 1)
        #expect(home.launcherLog.contains("ended with status 113. Could not find service."))
        #expect(try launchAndShow(after: 3_600).isEmpty)
        #expect(tools.calls == [kickstart, kickstart])
    }

    @Test func waitsFifteenMinutesAfterANetworkFailure() throws {
        defer { home.remove() }
        try home.writeStatus(result: "network", checkAge: 300, successAge: 3_600,
                             error: "could not reach Brave: the host name could not be found.")
        #expect(try launchAndShow().isEmpty)
        #expect(tools.calls.isEmpty)
    }

    @Test func triesAgainTwentyMinutesAfterANetworkFailure() throws {
        defer { home.remove() }
        try home.writeStatus(result: "network", checkAge: 1_200, successAge: 3_600,
                             error: "could not reach Brave: no connection could be made.")
        #expect(try launchAndShow().isEmpty)
        #expect(tools.calls == [kickstart])
        _ = try launchAndShow(after: 899)
        #expect(tools.calls.count == 1)
    }

    @Test func saysWhenTheUpdaterIsMissing() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 60, successAge: 60, error: "")
        try FileManager.default.removeItem(at: home.locations.installedPsplit)
        #expect(try launchAndShow()
            == [UpdateWatch.dailyCheckIsOff])
    }

    @Test func saysWhenTheUpdaterNeverFinishedACheckInThreeDays() throws {
        defer { home.remove() }
        try home.installUpdater(lastChanged: home.now.addingTimeInterval(-300_000))
        #expect(try launchAndShow() == ["The Brave updater was installed more than 3 days ago and has never finished a check. "
                + "Details: \(home.locations.updateLog.path)"])
        #expect(tools.calls == [kickstart])
    }

    @Test func neverRunsTheUpdaterScriptItself() throws {
        defer { home.remove() }
        try home.writeStatus(result: "ok", checkAge: 90_000, successAge: 90_000, error: "")
        _ = try launchAndShow()
        #expect(tools.calls.map(\.tool.path) == ["/bin/launchctl"])
    }
}

@Suite struct LauncherSessionTests {
    let home: TestHome
    let board: NoticeBoard

    init() throws {
        home = try TestHome()
        board = NoticeBoard(locations: home.locations, log: LogFile(home.locations.launcherLog))
    }

    private var stamp: URL { home.locations.notice("update-problem") }

    private func dailyNotice(_ text: String) throws -> Notice {
        let notice = DailyNotice(text: text, stampName: "update-problem", identity: text)
        return try #require(board.noticeUnlessShownToday(notice, at: home.now))
    }

    private func session(_ mode: Launch.Mode = .startProfile, show: @escaping (String) -> Void,
                         launch: @escaping () throws -> [Notice]) -> LauncherSession {
        LauncherSession(mode: mode, locations: home.locations, show: show, launch: launch)
    }

    @Test func showsEveryNoticeAndStampsItOnlyThen() throws {
        defer { home.remove() }
        let notice = try dailyNotice("first")
        var stampExistedWhenShown: [Bool] = []
        var shown: [String] = []
        let session = session(show: { text in
            shown.append(text)
            stampExistedWhenShown.append(home.exists(stamp))
        }, launch: { [notice] })
        #expect(!home.exists(stamp))
        #expect(session.run() == 0)
        #expect(shown == ["first"])
        #expect(stampExistedWhenShown == [true])
        #expect(home.launcherLog.contains("Showing: first"))
    }

    @Test func aStopIsLoggedShownAndEndsWithAnError() {
        defer { home.remove() }
        var shown: [String] = []
        let session = session(show: { shown.append($0) }, launch: { throw Problem("the profile name is not valid.") })
        #expect(session.run() == 1)
        #expect(shown == ["Stopped: the profile name is not valid."])
        #expect(home.launcherLog.contains("Stopped: the profile name is not valid."))
    }

    @Test func aStopInRefreshModeOpensNoWindow() {
        defer { home.remove() }
        var shown: [String] = []
        let session = session(.refreshCopyOnly, show: { shown.append($0) }, launch: { throw Problem("no source.") })
        #expect(session.run() == 1)
        #expect(shown.isEmpty)
        #expect(home.launcherLog.contains("Stopped: no source."))
    }

    @Test func noticesFromAReopenWhileAStopIsOnScreenAreShownToo() throws {
        defer { home.remove() }
        let later = try dailyNotice("later")
        var launches = 0
        var shown: [String] = []
        var session: LauncherSession?
        session = self.session(show: { text in
            shown.append(text)
            if shown.count == 1 {
                #expect(!home.exists(stamp))
                session?.reopen()
                #expect(!home.exists(stamp))
            }
        }, launch: {
            launches += 1
            if launches == 1 { throw Problem("first launch stopped.") }
            return [later]
        })
        #expect(session?.run() == 1)
        #expect(shown == ["Stopped: first launch stopped.", "later"])
        #expect(home.exists(stamp))
    }

    @Test func aStopFromAReopenIsShownAfterTheOpenNotice() throws {
        defer { home.remove() }
        let first = try dailyNotice("first")
        var launches = 0
        var shown: [String] = []
        var session: LauncherSession?
        session = self.session(show: { text in
            shown.append(text)
            if shown.count == 1 { session?.reopen() }
        }, launch: {
            launches += 1
            if launches == 2 { throw Problem("the data folder is missing.") }
            return [first]
        })
        #expect(session?.run() == 0)
        #expect(shown == ["first", "Stopped: the data folder is missing."])
    }

    @Test func aNoticeThatIsOnScreenOrWaitingIsNotQueuedTwice() throws {
        defer { home.remove() }
        let first = Notice(text: "first", stampToWriteWhenShown: nil)
        let second = Notice(text: "second", stampToWriteWhenShown: nil)
        var shown: [String] = []
        var session: LauncherSession?
        session = self.session(show: { text in
            shown.append(text)
            if shown.count == 1 { session?.reopen() }
        }, launch: { [first, second] })
        #expect(session?.run() == 0)
        #expect(shown == ["first", "second"])
    }
}

@Suite struct UpdateStatusTests {
    @Test func readsTheFirstValueOfEachKey() {
        let status = UpdateStatus(text: "last_result=failed\nlast_result=ok\nlast_error=team id.\nlast_check_epoch=1700000000\n")
        #expect(status.result == .failed)
        #expect(status.error == "team id.")
        #expect(status.lastCheck == 1_700_000_000)
        #expect(status.lastSuccess == 0)
        #expect(status.lastSuccessText.isEmpty)
    }

    @Test func dropsUnprintableCharactersAndCutsLongValues() {
        let status = UpdateStatus(text: "last_error=a\u{1B}[31mb\u{7}\(String(repeating: "c", count: 400))\n")
        #expect(status.error.hasPrefix("a[31mb"))
        #expect(status.error.count == 300)
    }

    @Test func treatsTimesThatAreNotShortNumbersAsZero() {
        #expect(UpdateStatus(text: "last_check_epoch=12a\n").lastCheck == 0)
        #expect(UpdateStatus(text: "last_check_epoch=1234567890123\n").lastCheck == 0)
        #expect(UpdateStatus(text: "last_check_epoch=-5\n").lastCheck == 0)
    }
}

@Suite struct NoticeBoardTests {
    let home: TestHome
    let board: NoticeBoard

    init() throws {
        home = try TestHome()
        board = NoticeBoard(locations: home.locations, log: LogFile(home.locations.launcherLog))
    }

    private func isDue(_ text: String, identity: String? = nil, after seconds: TimeInterval = 0) -> Bool {
        let notice = DailyNotice(text: text, stampName: "update-problem", identity: identity ?? text)
        guard let due = board.noticeUnlessShownToday(notice, at: home.now.addingTimeInterval(seconds)) else { return false }
        due.stampToWriteWhenShown.map { _ = board.record($0) }
        return true
    }

    @Test func aDifferentMessageIsShownTheSameDay() {
        defer { home.remove() }
        #expect(isDue("first"))
        #expect(!isDue("first", after: 10))
        #expect(isDue("second", after: 20))
    }

    @Test func theSameIdentityCountsAsTheSameMessage() {
        defer { home.remove() }
        #expect(isDue("no success", identity: "no success"))
        #expect(!isDue("no success, reason", identity: "no success", after: 10))
    }

    @Test func aNoticeStaysDueUntilItsStampIsWritten() {
        defer { home.remove() }
        let notice = DailyNotice(text: "first", stampName: "update-problem", identity: "first")
        #expect(board.noticeUnlessShownToday(notice, at: home.now) != nil)
        #expect(board.noticeUnlessShownToday(notice, at: home.now) != nil)
    }

    @Test func aStampWrittenInAnotherFormatDoesNotHideTheMessage() throws {
        defer { home.remove() }
        try home.write("1234567 \(Int(home.now.timeIntervalSince1970))\n", to: home.locations.notice("update-problem"))
        #expect(isDue("first"))
    }

    @Test func aStampThatCannotBeWrittenIsLogged() throws {
        defer { home.remove() }
        try home.write("in the way", to: home.locations.notices)
        #expect(isDue("first"))
        #expect(home.launcherLog.contains("Could not write"))
    }
}
