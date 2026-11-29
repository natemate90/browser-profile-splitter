import Foundation

struct UpdateWatch {
    struct Advice {
        let problem: DailyNotice?
        let shortestPauseBetweenUpdaterStarts: Int?
    }

    static let threeDays = 259_200
    static let oneDay = 86_400
    static let oneHour = 3_600
    static let quarterHour = 900
    static let dailyCheckIsOff = "The daily check for a new Brave is off, so Brave gets no updates. "
        + "Turn it on in Browser Profile Splitter, under Updates."

    private let locations: Locations
    private let now: Int

    init(locations: Locations, now: Date) {
        self.locations = locations
        self.now = Timestamp.wholeSeconds(now)
    }

    var advice: Advice {
        guard Files.isFile(locations.updateStatus) || updater != nil else {
            return Advice(problem: nil, shortestPauseBetweenUpdaterStarts: nil)
        }
        let status = UpdateStatus.read(from: locations.updateStatus)
        return Advice(problem: problem(in: status), shortestPauseBetweenUpdaterStarts: pauseBeforeNextStart(after: status))
    }

    private var details: String { "Details: \(locations.updateLog.path)" }

    private var updater: DailyJobProgram? { DailyJobProgram.found(in: locations) }

    private var updaterAge: Int {
        let installed = updater.flatMap { $0.installTime(in: locations) }
        return installed.map { now - Timestamp.wholeSeconds($0) } ?? 0
    }

    private func problem(in status: UpdateStatus) -> DailyNotice? {
        if status.result == .failed { return lastUpdateFailed(status) }
        if updater?.canRun != true { return updaterMissing }
        if status.lastSuccess > 0 {
            return now - status.lastSuccess > UpdateWatch.threeDays ? noRecentSuccess(status) : nil
        }
        return updaterAge > UpdateWatch.threeDays ? neverFinished : nil
    }

    private func lastUpdateFailed(_ status: UpdateStatus) -> DailyNotice {
        let reason = status.error.isEmpty ? "no reason was recorded" : status.error
        return notice("The last Brave update failed: \(reason) Brave keeps working on the version it has. \(details)")
    }

    private var updaterMissing: DailyNotice {
        notice(UpdateWatch.dailyCheckIsOff)
    }

    private func noRecentSuccess(_ status: UpdateStatus) -> DailyNotice {
        let summary = "No Brave update check has succeeded since \(status.lastSuccessText). Brave may be out of date."
        let lastReason = status.result == .network && !status.error.isEmpty ? " Last reason: \(status.error)" : ""
        return DailyNotice(text: "\(summary)\(lastReason) \(details)", stampName: "update-problem", identity: summary)
    }

    private var neverFinished: DailyNotice {
        notice("The Brave updater was installed more than 3 days ago and has never finished a check. \(details)")
    }

    private func notice(_ text: String) -> DailyNotice {
        DailyNotice(text: text, stampName: "update-problem", identity: text)
    }

    private func pauseBeforeNextStart(after status: UpdateStatus) -> Int? {
        let sinceLastCheck = now - status.lastCheck
        if status.result == .network {
            return sinceLastCheck > UpdateWatch.quarterHour ? UpdateWatch.quarterHour : nil
        }
        return sinceLastCheck > UpdateWatch.oneDay ? UpdateWatch.oneHour : nil
    }
}
