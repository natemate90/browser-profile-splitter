import Foundation
import SplitterCore

@MainActor
final class UpdatesModel: ObservableObject {
    @Published private(set) var state: UpdatesState?
    @Published private(set) var outcome: String?
    @Published var notice: String?

    let core: Core
    let activity = Activity()
    let dailyCheck = Activity()

    init(core: Core) {
        self.core = core
    }

    var hasBrave: Bool { state?.masterVersion != nil }
    var dailyCheckIsOn: Bool { state.map { $0.jobIsLoaded && $0.installedUpdater != nil } ?? false }
    var installedText: String { state?.masterVersion.map { "Brave \($0)" } ?? "Not fetched yet" }
    var latestText: String { state?.latestVersion.map { "Brave \($0)" } ?? "Not known yet" }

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
        guard let state, state.jobIsLoaded != (state.installedUpdater != nil) else { return nil }
        return state.jobIsLoaded
            ? "The daily check is loaded, but its program is missing. Turn it on again."
            : "The daily check is installed, but macOS has not loaded it. Turn it on again."
    }

    func refresh() async {
        let core = core
        switch await Background.result(of: { try core.updates { _ in }.state(comparedWith: nil) }) {
        case .success(let found): state = found
        case .failure(let error): activity.problem = PlainText.sentence(error)
        }
    }

    func checkNow() async {
        await run(checkOnly: true)
    }

    func updateNow() async {
        await run(checkOnly: false)
    }

    func cancel() {
        activity.cancel()
    }

    func setDailyCheck(_ shouldBeOn: Bool) async {
        let core = core
        if shouldBeOn {
            let done = await dailyCheck.run { messages, _ in try core.updates(messages).turnOn(installing: core.shipped) }
            if done != nil { notice = UpdatesModel.noticeAfterTurningOn }
        } else {
            let done = await dailyCheck.run { messages, _ in try core.updates(messages).turnOff() }
            if let done { notice = UpdatesModel.notice(after: done) }
        }
        await refresh()
    }

    static let noticeAfterTurningOn = "The daily check is on. It runs at 11:17 each day and at login, and a first "
        + "check runs now. macOS shows a \"background item added\" notice for psplit. That is expected."

    static func notice(after done: UpdatesTurnedOff) -> String {
        let left = done.notRemoved.map { "Could not remove \(PlainText.path($0))." }
        return (["The daily check is off. The fetched Brave is kept."] + left).joined(separator: " ")
    }

    static func sentence(for outcome: UpdateOutcome) -> String {
        switch outcome {
        case .updated(let version):
            return "Brave \(version) was fetched and checked. Each profile takes it at its next start."
        case .nothingToDo(let master):
            return master.map { "Brave \($0) is the latest version." } ?? "There is nothing to do."
        case .updateAvailable(let version):
            return "Brave \(version) is available. Click \"Update Now\" to fetch it."
        case .anotherRunIsInProgress:
            return "Another update is running. Try again in a moment."
        case .failed(let failure):
            return failure.sentence
        }
    }

    private func run(checkOnly: Bool) async {
        let core = core
        outcome = nil
        let ended = await activity.run { messages, stop in
            core.updates(messages).updateNow(checkOnly: checkOnly, stop: stop)
        }
        if case .failed(let failure)? = ended {
            activity.fail(failure.sentence)
        } else {
            outcome = ended.map(UpdatesModel.sentence)
        }
        await refresh()
    }
}
