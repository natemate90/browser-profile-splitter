import Foundation
import SplitterCore

@MainActor
final class RemovalModel: ObservableObject, Identifiable {
    static let wordThatDeletesData = "delete"
    static let needsTheWord = "Type \"\(wordThatDeletesData)\" to remove the profile data. Nothing was changed."
    static let listChanged = "The list has changed since it was shown. Read it again. Nothing was changed."

    @Published private(set) var plan: RemovalPlan?
    @Published private(set) var result: RemovalResult?
    @Published private(set) var wantsToDeleteData = false
    @Published var typedWord = ""
    @Published var userSaysAnotherBrowserIsTheDefault = false

    let subject: RemovalPlan.Subject
    let activity: Activity
    private let services: Services
    private var plansAsked = 0

    init(of subject: RemovalPlan.Subject, services: Services, longWork: LongWork) {
        self.subject = subject
        self.services = services
        activity = Activity(longWork: longWork)
    }

    var title: String { RemovalText.title(for: subject, after: result) }
    var isStopped: Bool { !isDone && !(plan?.reasonsThatStopIt.isEmpty ?? true) }
    var buttonTitle: String { RemovalText.buttonTitle(for: subject, deletingData: wantsToDeleteData) }
    var hasDataToDelete: Bool { !(plan?.profileData.isEmpty ?? true) }
    var isDone: Bool { result != nil }
    var offersToDeleteData: Bool { hasDataToDelete || wantsToDeleteData || !(plan?.keptSettings.isEmpty ?? true) }
    var groups: [RemovalText.Group] { plan.map(RemovalText.groups) ?? [] }
    var summary: [String] { result.map { RemovalText.summary(of: $0, after: plan) } ?? [] }
    var hasTheWordThatDeletesData: Bool { typedWord == RemovalModel.wordThatDeletesData }

    var canRemove: Bool {
        guard let plan, !isDone, !activity.isBusy else { return false }
        let hasWordAboutBrowser = !plan.needsWordThatAnotherBrowserIsTheDefault || userSaysAnotherBrowserIsTheDefault
        let hasWordAboutData = !plan.deletesData || hasTheWordThatDeletesData
        return plan.reasonsThatStopIt.isEmpty && !plan.hasNothingToRemove && hasWordAboutBrowser && hasWordAboutData
    }

    func showPlan(deletingData: Bool = false) async {
        plansAsked += 1
        let asked = plansAsked
        wantsToDeleteData = deletingData
        typedWord = ""
        plan = nil
        let (subject, services) = (subject, services)
        let made = await activity.read { try RemovalModel.plan(of: subject, deletingData: deletingData, services) }
        if asked == plansAsked { plan = made }
    }

    func lookAgainWhileStopped() async {
        guard isStopped, !activity.isBusy, let shown = plan else { return }
        let (asked, subject, services) = (plansAsked, subject, services)
        let current = try? await Blocking.run {
            try RemovalModel.plan(of: subject, deletingData: shown.deletesData, services)
        }
        guard asked == plansAsked, !activity.isBusy, let current, !current.listsTheSame(as: shown) else { return }
        plan = current
        typedWord = ""
    }

    func remove() async {
        guard let shown = plan, !isDone, !activity.isBusy else { return }
        guard !shown.deletesData || hasTheWordThatDeletesData else {
            return activity.refuse(RemovalModel.needsTheWord)
        }
        guard canRemove else { return }
        let (subject, services, saysOtherBrowser) = (subject, services, userSaysAnotherBrowserIsTheDefault)
        let typedTheWord = hasTheWordThatDeletesData
        let ended = await activity.run(RemovalText.work(for: subject)) { messages, _ -> Ended in
            let current = try RemovalModel.plan(of: subject, deletingData: shown.deletesData, services)
            guard current.listsTheSame(as: shown) else { return .listChanged(current) }
            let confirmation = typedTheWord ? DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: current) : nil
            return .removed(try RemovalModel.remove(current, confirmation: confirmation,
                                                    userSaysAnotherBrowserIsTheDefault: saysOtherBrowser,
                                                    services, messages))
        }
        switch ended {
        case .removed(let done)?:
            result = done
        case .listChanged(let current)?:
            plan = current
            typedWord = ""
            activity.refuse(RemovalModel.listChanged)
        case nil:
            break
        }
    }

    private enum Ended {
        case removed(RemovalResult)
        case listChanged(RemovalPlan)
    }

    private nonisolated static func plan(of subject: RemovalPlan.Subject, deletingData: Bool,
                                         _ services: Services) throws -> RemovalPlan {
        switch subject {
        case .profile(let name, _): return try services.profiles { _ in }.removalPlan(for: name, deletingData: deletingData)
        case .everything: return try services.uninstall { _ in }.plan(deletingData: deletingData)
        }
    }

    private nonisolated static func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?,
                                           userSaysAnotherBrowserIsTheDefault: Bool, _ services: Services,
                                           _ messages: @escaping MessageSink) throws -> RemovalResult {
        switch plan.subject {
        case .profile:
            return try services.profiles(messages).remove(plan, confirmation: confirmation)
        case .everything:
            return try services.uninstall(messages).perform(
                plan, confirmation: confirmation,
                userSaysAnotherBrowserIsTheDefault: userSaysAnotherBrowserIsTheDefault)
        }
    }
}
