import Foundation
import SplitterCore

@MainActor
final class UpdatesModel: ObservableObject {
    static let stopped = "The update was stopped before it finished."
    static let schedule = "at \(Updates.dailyRunTime) each day and at login"
    static let noticeAfterTurningOn = "The daily check is on. It runs \(schedule), and a first check runs now. "
        + "macOS shows a \"background item added\" notice for psplit. That is expected."

    @Published private(set) var state: UpdatesState?
    @Published private(set) var outcome: String?
    @Published var notice: String?

    let activity: Activity
    let dailyCheck: Activity
    private let services: Services

    init(services: Services, longWork: LongWork) {
        self.services = services
        activity = Activity(longWork: longWork)
        dailyCheck = Activity(longWork: longWork)
    }

    var hasBrave: Bool { state?.masterVersion != nil }
    var dailyCheckIsOn: Bool { state?.dailyCheck == .on }
    var fetchedText: String { state?.masterVersion.map(PlainText.brave) ?? "Not fetched yet" }
    var fetchedDetail: String { state?.masterVersion.map { "App version \($0)" } ?? "" }
    var latestText: String { state?.latestVersion.map(PlainText.brave) ?? "Not known yet" }

    var lastCheckText: String {
        guard let state, let time = state.lastCheck, let result = state.lastResult else { return "Never" }
        let when = time.formatted(date: .abbreviated, time: .shortened)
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
        if let found { state = found }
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

    static func sentence(for outcome: UpdateOutcome) -> String {
        switch outcome {
        case .updated(let version):
            return "\(PlainText.brave(version)) was fetched and checked. Each profile takes it at its next start."
        case .nothingToDo(let master):
            return master.map { "\(PlainText.brave($0)) is the latest version." } ?? "There is nothing to do."
        case .updateAvailable(let version):
            return "\(PlainText.brave(version)) is available. Click \"Update Now\" to fetch it."
        case .anotherRunIsInProgress:
            return "Another update is running. Try again in a moment."
        case .failed(let failure):
            return failure.sentence
        }
    }

    private func run(checkOnly: Bool) async {
        let services = services
        outcome = nil
        let ended = await activity.run(checkOnly ? "Checking for a new Brave" : "Updating Brave") { messages, stop in
            let ended = services.updates(messages).updateNow(checkOnly: checkOnly, stop: stop)
            if case .failed(let failure) = ended { throw PlainProblem(failure.sentence) }
            return ended
        }
        outcome = ended.map(UpdatesModel.sentence) ?? (activity.wasStopped ? UpdatesModel.stopped : nil)
        await refresh()
    }
}
