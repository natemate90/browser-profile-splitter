import Foundation
import SplitterCore

enum RemovalText {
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
    static let regularBrave = "The regular Brave and Chrome in /Applications and their own data. They are never touched."

    static let linkSettings = "The link settings and the click log"

    static func title(for subject: RemovalPlan.Subject, after result: RemovalResult? = nil) -> String {
        switch (subject, result?.problemCount) {
        case (.profile(let name, let browser), nil): return "Remove \(browser.title(of: name))?"
        case (.profile(let name, let browser), 0?): return "\(browser.title(of: name)) was removed"
        case (.profile(let name, let browser), _?): return "\(browser.title(of: name)) was not removed completely"
        case (.everything, nil): return "Uninstall everything?"
        case (.everything, 0?): return "Everything was uninstalled"
        case (.everything, _?): return "Not everything was uninstalled"
        }
    }

    static func work(for subject: RemovalPlan.Subject) -> String {
        switch subject {
        case .profile(let name, let browser): return "Removing \(browser.title(of: name))"
        case .everything: return "Uninstalling everything"
        }
    }

    static func buttonTitle(for subject: RemovalPlan.Subject, deletingData: Bool) -> String {
        let verb = subject == .everything ? "Uninstall" : "Remove"
        return deletingData ? "\(verb) and Delete Data" : verb
    }

    static func groups(for plan: RemovalPlan) -> [Group] {
        let data = plan.deletesData ? plan.profileData : []
        let dataFolders = data.map(\.folder)
        let all = [
            Group(title: stops, lines: plan.reasonsThatStopIt.map(\.sentence)),
            Group(title: deletedData, lines: data.map { "\($0.profile.text), \(PlainText.size($0.bytes)): \(PlainText.path($0.folder))" }),
            Group(title: trashed, lines: plan.movedToTrash.filter { !dataFolders.contains($0) }.map(PlainText.path)),
            Group(title: deletedForGood, lines: plan.deletedForGood.map(PlainText.path)),
            Group(title: kept, lines: plan.keptData.map { "Profile data of \($0.profile.text): \(PlainText.path($0.folder))" }
                + plan.keptSettings.map { "\(linkSettings): \(PlainText.path($0))" } + [regularBrave]),
            Group(title: leftAlone, lines: plan.leftAlone.map { "\(PlainText.path($0.place)) (\($0.reason))" }),
        ]
        return all.filter { !$0.lines.isEmpty }
    }

    static func summary(of result: RemovalResult, after plan: RemovalPlan?) -> [String] {
        let trashed = result.removed.filter { if case .movedToTrash = $0.outcome { return true } else { return false } }.count
        let deletedOutright = (plan?.deletedForGood ?? []).filter { !result.notDeleted.contains($0) }.count
        let deleted = deletedOutright + result.removed.filter { $0.outcome == .deletedForGood }.count
        let problems = result.notDeleted.map { "Could not delete: \(PlainText.path($0))" }
            + [result.reasonTheRouterStays.map { "The link router could not be removed: \($0)" }].compactMap { $0 }
            + result.removed.compactMap(problem)
        let kept = plan?.keptData.map { "The profile data is kept: \(PlainText.path($0.folder))" } ?? []
        return [outcome(of: result)] + problems + [trashedLine(trashed), deletedLine(deleted)].compactMap { $0 } + kept
    }

    private static func outcome(of result: RemovalResult) -> String {
        guard result.problemCount > 0 else { return "Done." }
        return "\(PlainText.counted(result.problemCount, "item", "items")) could not be removed."
    }

    private static func trashedLine(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return "\(PlainText.counted(count, "item", "items")) went to the Trash. Empty the Trash to free the disk space."
    }

    private static func deletedLine(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return "\(PlainText.counted(count, "item was", "items were")) deleted for good."
    }

    private static func problem(with item: RemovedItem) -> String? {
        switch item.outcome {
        case .changedSinceListed: return "Left alone, it changed since the list was made: \(PlainText.path(item.place))"
        case .notRemoved: return "Could not remove: \(PlainText.path(item.place))"
        case .alreadyGone, .movedToTrash, .deletedForGood: return nil
        }
    }
}
