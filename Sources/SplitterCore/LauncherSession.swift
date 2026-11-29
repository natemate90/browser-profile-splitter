import Foundation

public final class LauncherSession {
    private let mode: Launch.Mode
    private let board: NoticeBoard
    private let log: LogFile
    private let launch: () throws -> [Notice]
    private let show: (String) -> Void
    private var waiting: [Notice] = []
    private var textOnScreen: String?

    public convenience init(executable: URL?, arguments: [String], show: @escaping (String) -> Void) {
        let locations = Locations.ofCurrentUser
        let mode = Launch.Mode(arguments: arguments)
        self.init(mode: mode, locations: locations, show: show) {
            try Launch.onThisMac(executable: executable, mode: mode, locations: locations).run()
        }
    }

    init(mode: Launch.Mode, locations: Locations, show: @escaping (String) -> Void,
         launch: @escaping () throws -> [Notice]) {
        let log = LogFile(locations.launcherLog)
        self.mode = mode
        self.board = NoticeBoard(locations: locations, log: log)
        self.log = log
        self.launch = launch
        self.show = show
    }

    public func run() -> Int32 {
        let didLaunch = launchAndQueueNotices()
        showWaitingNotices()
        return didLaunch ? 0 : 1
    }

    public func reopen() {
        _ = launchAndQueueNotices()
    }

    private func launchAndQueueNotices() -> Bool {
        do {
            queue(try launch())
            return true
        } catch {
            reportStop(error.localizedDescription)
            return false
        }
    }

    private func reportStop(_ reason: String) {
        let text = "Stopped: \(reason)"
        log.record(text)
        StandardError.write(text)
        if mode == .startProfile {
            queue([Notice(text: text, stampToWriteWhenShown: nil)])
        }
    }

    private func queue(_ notices: [Notice]) {
        for notice in notices where !isOnScreenOrWaiting(notice) {
            waiting.append(notice)
        }
    }

    private func isOnScreenOrWaiting(_ notice: Notice) -> Bool {
        notice.text == textOnScreen || waiting.contains { $0.text == notice.text }
    }

    private func showWaitingNotices() {
        while !waiting.isEmpty {
            let notice = waiting.removeFirst()
            textOnScreen = notice.text
            recordShowing(of: notice)
            show(notice.text)
            textOnScreen = nil
        }
    }

    private func recordShowing(of notice: Notice) {
        log.record("Showing: \(notice.text)")
        if let stamp = notice.stampToWriteWhenShown {
            board.record(stamp)
        }
    }
}
