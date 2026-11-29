import Foundation
import SplitterCore

@MainActor
final class RemovalModel: ObservableObject, Identifiable {
    typealias Planning = (_ deletingData: Bool) throws -> RemovalPlan
    typealias Removing = (_ plan: RemovalPlan, _ confirmation: DataDeletionConfirmation?,
                          _ anotherBrowserIsTheDefault: Bool, _ messages: @escaping MessageSink) throws -> RemovalResult

    @Published private(set) var plan: RemovalPlan?
    @Published private(set) var result: RemovalResult?
    @Published var isAskingToDeleteData = false
    @Published var userSaysAnotherBrowserIsTheDefault = false

    let title: String
    let activity = Activity()
    private let makePlan: Planning
    private let perform: Removing

    init(title: String, plan: @escaping Planning, remove: @escaping Removing) {
        self.title = title
        makePlan = plan
        perform = remove
    }

    static func ofProfile(_ name: ProfileName, core: Core) -> RemovalModel {
        RemovalModel(title: "Remove Brave \(name.text)?",
                     plan: { try core.profiles { _ in }.removalPlan(for: name, deletingData: $0) },
                     remove: { plan, confirmation, _, messages in
                         try core.profiles(messages).remove(plan, confirmation: confirmation)
                     })
    }

    static func ofEverything(core: Core) -> RemovalModel {
        RemovalModel(title: "Uninstall everything?",
                     plan: { try core.uninstall { _ in }.plan(deletingData: $0) },
                     remove: { plan, confirmation, anotherBrowserIsTheDefault, messages in
                         try core.uninstall(messages).perform(
                             plan, confirmation: confirmation,
                             userSaysAnotherBrowserIsTheDefault: anotherBrowserIsTheDefault)
                     })
    }

    var deletesData: Bool { plan?.deletesData ?? false }
    var hasDataToDelete: Bool { !(plan?.profileData.isEmpty ?? true) }
    var isDone: Bool { result != nil }
    var groups: [RemovalList.Group] { plan.map(RemovalList.groups) ?? [] }
    var summary: [String] { result.map { RemovalList.summary(of: $0, after: plan) } ?? [] }

    var canRemove: Bool {
        guard let plan, !isDone, !activity.isBusy else { return false }
        let hasTheWord = !plan.needsWordThatAnotherBrowserIsTheDefault || userSaysAnotherBrowserIsTheDefault
        return plan.reasonsThatStopIt.isEmpty && !plan.hasNothingToRemove && hasTheWord
    }

    func load(deletingData: Bool = false) async {
        let makePlan = makePlan
        let made = await activity.run { _, _ in try makePlan(deletingData) }
        if let made { plan = made }
    }

    func remove() async {
        guard let plan, canRemove else { return }
        guard !plan.deletesData else {
            isAskingToDeleteData = true
            return
        }
        await remove(plan, confirmation: nil)
    }

    func removeAfterTheUserConfirmedDeletingTheData() async {
        guard let plan, canRemove,
              let confirmation = DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan) else { return }
        await remove(plan, confirmation: confirmation)
    }

    private func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?) async {
        let (perform, hasTheWord) = (perform, userSaysAnotherBrowserIsTheDefault)
        result = await activity.run { messages, _ in try perform(plan, confirmation, hasTheWord, messages) }
    }
}
