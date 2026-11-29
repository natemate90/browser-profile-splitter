import Foundation
import SplitterCore

enum RemovalList {
    struct Group: Identifiable, Equatable {
        let title: String
        let lines: [String]

        var id: String { title }
    }

    static let stops = "This stops the removal"
    static let deletedData = "Profile data that is deleted, with its logins, history and bookmarks"
    static let trashed = "Moved to the Trash"
    static let deletedForGood = "Deleted for good"
    static let kept = "Kept"
    static let leftAlone = "Left alone"
    static let regularBrave = "The regular Brave in /Applications and its own data. They are never touched."

    static func groups(for plan: RemovalPlan) -> [Group] {
        let data = plan.deletesData ? plan.profileData : []
        let dataFolders = data.map(\.folder)
        let all = [
            Group(title: stops, lines: plan.reasonsThatStopIt.map(\.sentence)),
            Group(title: deletedData, lines: data.map { "\($0.profile.text), \(PlainText.size($0.bytes)): \(PlainText.path($0.folder))" }),
            Group(title: trashed, lines: plan.movedToTrash.filter { !dataFolders.contains($0) }.map(PlainText.path)),
            Group(title: deletedForGood, lines: plan.deletedForGood.map(PlainText.path)),
            Group(title: kept, lines: plan.keptData.map { "Profile data of \($0.profile.text): \(PlainText.path($0.folder))" }
                + [regularBrave]),
            Group(title: leftAlone, lines: plan.leftAlone.map { "\(PlainText.path($0.place)) (\($0.reason))" }),
        ]
        return all.filter { !$0.lines.isEmpty }
    }

    static func summary(of result: RemovalResult, after plan: RemovalPlan?) -> [String] {
        let removed = result.removed.filter { !$0.outcome.isProblem && $0.outcome != .alreadyGone }
        let kept = plan?.keptData.map { "The profile data is kept: \(PlainText.path($0.folder))" } ?? []
        let problems = result.notDeleted.map { "Could not delete: \(PlainText.path($0))" }
            + [result.reasonTheRouterStays.map { "The link router could not be removed: \($0)" }].compactMap { $0 }
            + result.removed.compactMap(problem)
        let outcome = result.problemCount == 0 ? "Done." : "\(result.problemCount) item(s) could not be removed."
        return [outcome] + problems + ["\(removed.count) item(s) went to the Trash. Empty the Trash to free the disk space."]
            + kept
    }

    private static func problem(with item: RemovedItem) -> String? {
        switch item.outcome {
        case .changedSinceListed: return "Left alone, it changed since the list was made: \(PlainText.path(item.place))"
        case .notRemoved: return "Could not remove: \(PlainText.path(item.place))"
        case .alreadyGone, .movedToTrash, .deletedForGood: return nil
        }
    }
}
