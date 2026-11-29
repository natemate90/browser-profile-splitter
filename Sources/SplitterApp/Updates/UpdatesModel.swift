import Foundation
import SplitterCore

@MainActor
final class UpdatesModel: ObservableObject {
    struct CheckFromHere: Equatable {
        let time: Date
        let latestVersion: String?
        let failure: String?
    }

    static let stopped = "The update was stopped before it finished."
    static let schedule = "at \(Updates.dailyRunTime) each day and at login"
    static let noticeAfterTurningOn = "The daily check is on. It runs \(schedule), and a first check runs now. "
        + "macOS shows a \"background item added\" notice for psplit. That is expected."

    @Published private(set) var state: UpdatesState?
    @Published private(set) var checkFromHere: CheckFromHere?
    @Published private(set) var outcome: String?
    @Published var notice: String?

    let activity: Activity
    let dailyCheck: Activity
    private let services: Services
    private let now: () -> Date

    init(services: Services, longWork: LongWork, now: @escaping () -> Date = Date.init) {
        self.services = services
        self.now = now
        activity = Activity(longWork: longWork)
        dailyCheck = Activity(longWork: longWork)
    }

    var hasBrave: Bool { state?.masterVersion != nil }
    var dailyCheckIsOn: Bool { state?.dailyCheck == .on }
    var fetchedText: String { state?.masterVersion.map(PlainText.brave) ?? "Not fetched yet" }
    var fetchedDetail: String { state?.masterVersion.map { "App version \($0)" } ?? "" }

    var latestText: String {
        let latest = newestCheckFromHere?.latestVersion ?? state?.latestVersion
        return latest.map(PlainText.brave) ?? "Not known yet"
    }

    var lastCheckText: String {
        if let check = newestCheckFromHere {
            return "\(UpdatesModel.text(of: check.time)). \(check.failure ?? "It succeeded.")"
        }
        guard let state, let time = state.lastCheck, let result = state.lastResult else { return "Never" }
        let when = UpdatesModel.text(of: time)
        switch result {
        case .succeeded: return "\(when). It succeeded."
        case .failed: return "\(when). It failed: \(state.lastMessage)"
        case .couldNotReachBrave: return "\(when). Brave could not be reached."
        }
    }

    var dailyCheckProblem: String? {
        switch state?.dailyCheck {
        case .loadedWithoutItsProgram?: return "The daily check is loaded, but its program is missing. Turn it on again."
        case .installedButNotLoaded?: return "The daily check is installed, but macOS has not loaded it. Turn it on again."
        case .on?, .off?, nil: return nil
        }
    }

    func refresh() async {
        let services = services
        let found = await activity.read { try services.updates { _ in }.state(comparedWith: nil) }
        if let found, found != state { state = found }
    }

    func checkNow() async {
        await run(checkOnly: true)
    }

    func updateNow() async {
        await run(checkOnly: false)
    }

    func stop() {
        activity.stopWork()
    }

    func setDailyCheck(_ shouldBeOn: Bool) async {
        let services = services
        notice = nil
        if shouldBeOn {
            let done = await dailyCheck.run("Turning the daily check on") { messages, _ in
                try services.updates(messages).turnOn(installing: services.shipped)
            }
            if done != nil { notice = UpdatesModel.noticeAfterTurningOn }
        } else {
            let done = await dailyCheck.run("Turning the daily check off") { messages, _ in
                try services.updates(messages).turnOff()
            }
            if let done { notice = UpdatesModel.notice(after: done) }
        }
        await refresh()
    }

    static func notice(after done: UpdatesTurnedOff) -> String {
        let left = done.notRemoved.map { "Could not remove \(PlainText.path($0))." }
        return (["The daily check is off. The fetched Brave is kept."] + left).joined(separator: " ")
    }

    static func sentence(for outcome: UpdateOutcome, checkOnly: Bool) -> String {
        switch outcome {
        case .updated(let version):
            return "\(PlainText.brave(version)) was fetched and checked. Each profile takes it at its next start."
        case .nothingToDo(let master?):
            return checkOnly
                ? "\(PlainText.brave(master)) is the latest version."
                : "Nothing was fetched. \(PlainText.brave(master)) is already the latest version."
        case .nothingToDo(nil):
            return "There is nothing to do."
        case .updateAvailable(let version):
            return "\(PlainText.brave(version)) is available. Click \"Update Now\" to fetch it."
        case .anotherRunIsInProgress:
            return "Another update is running. Try again in a moment."
        case .failed(let failure):
            return failure.sentence
        }
    }

    private var newestCheckFromHere: CheckFromHere? {
        guard let checkFromHere, (state?.lastCheck ?? .distantPast) <= checkFromHere.time else { return nil }
        return checkFromHere
    }

    private func run(checkOnly: Bool) async {
        let services = services
        outcome = nil
        notice = nil
        let note = FailureNote()
        let ended = await activity.run(checkOnly ? "Checking for a new Brave" : "Updating Brave") { messages, stop in
            let ended = services.updates(messages).updateNow(checkOnly: checkOnly, stop: stop)
            if case .failed(let failure) = ended {
                note.failure = failure
                throw PlainProblem(failure.sentence)
            }
            return ended
        }
        outcome = ended.map { UpdatesModel.sentence(for: $0, checkOnly: checkOnly) }
            ?? (activity.wasStopped ? UpdatesModel.stopped : nil)
        remember(ended, note.failure)
        await refresh()
    }

    private final class FailureNote {
        var failure: UpdateFailure?
    }

    private func remember(_ ended: UpdateOutcome?, _ failure: UpdateFailure?) {
        switch (ended, failure) {
        case (.updated(let version)?, _), (.updateAvailable(let version)?, _), (.nothingToDo(let version?)?, _):
            checkFromHere = CheckFromHere(time: now(), latestVersion: version, failure: nil)
        case (nil, let failure?) where failure != .stopped:
            checkFromHere = CheckFromHere(time: now(), latestVersion: state?.latestVersion, failure: failure.sentence)
        default:
            break
        }
    }

    private static func text(of time: Date) -> String {
        time.formatted(date: .abbreviated, time: .shortened)
    }
}
