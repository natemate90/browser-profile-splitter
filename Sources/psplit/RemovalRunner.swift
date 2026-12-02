import Foundation
import SplitterCore

struct RemovalRunner {
    typealias Removal = (_ confirmation: DataDeletionConfirmation?, _ anotherBrowserIsTheDefault: Bool) throws -> RemovalResult

    let console: Console

    func run(_ plan: RemovalPlan, dryRun: Bool, assumeYes: Bool, remove: Removal) throws {
        show(plan)
        if dryRun { return console.line("Dry run. Nothing was changed.") }
        guard plan.reasonsThatStopIt.isEmpty else {
            throw TerminalStop("see the list above. Nothing was changed.")
        }
        if plan.hasNothingToRemove { return console.line("There is nothing to remove.") }
        guard assumeYes || hears("yes", after: "Type yes to go on, or anything else to stop: ") else {
            throw TerminalStop("you did not type yes. Nothing was changed.")
        }
        let anotherBrowserIsTheDefault = try wordThatAnotherBrowserIsTheDefault(neededFor: plan)
        let confirmation = try confirmationToDeleteData(listedIn: plan)
        console.line("")
        let done = try remove(confirmation, anotherBrowserIsTheDefault)
        report(done, after: plan)
        console.line("")
        sayWhatIsKept(in: plan)
        guard done.problemCount == 0 else {
            throw TerminalStop("\(done.problemCount) item(s) could not be removed. See the lines above.")
        }
        console.line("Done.")
    }

    func hearsThatAnotherBrowserIsTheDefault() -> Bool {
        console.line("")
        console.line("The default browser could not be read.")
        console.line("Open System Settings, then Desktop & Dock.")
        console.line("\"Default web browser\" must name a browser other than Brave Link Router.")
        return hears("yes", after: "Type yes when another browser is the default: ")
    }

    private func hears(_ word: String, after question: String) -> Bool {
        guard console.isAtTerminal else {
            console.line("There is no terminal to ask at.")
            return false
        }
        return console.hears(word, after: question)
    }

    private func list(_ title: String, _ lines: [String]) {
        guard !lines.isEmpty else { return }
        console.line("")
        console.line(title)
        lines.forEach { console.line("  \($0)") }
    }

    private func show(_ plan: RemovalPlan) {
        let kept = plan.keptData.map {
            "Profile data of \($0.profile.text), with its logins, history and bookmarks: \($0.folder.path)"
        }
        list("Deleted for good:", plan.deletedForGood.map(\.path))
        list("Moved to the Trash, or deleted for good when the Trash does not take it:", plan.movedToTrash.map(\.path))
        let settings = plan.keptSettings.map { "The link settings and the click log: \($0.path)" }
        list("Kept:", kept + settings + ["The regular Brave and Chrome in /Applications and their own data. They are never touched."])
        list("Left alone:", plan.leftAlone.map { "\($0.place.path) (\($0.reason))" })
        if plan.needsWordThatAnotherBrowserIsTheDefault {
            list("Default browser:", ["It could not be read. You are asked to confirm it before the router is removed."])
        }
        list("This stops the run:", plan.reasonsThatStopIt.map(\.sentence))
        console.line("")
    }

    private func wordThatAnotherBrowserIsTheDefault(neededFor plan: RemovalPlan) throws -> Bool {
        guard plan.needsWordThatAnotherBrowserIsTheDefault else { return false }
        guard hearsThatAnotherBrowserIsTheDefault() else {
            throw TerminalStop("the default browser was not confirmed. Nothing was changed.")
        }
        return true
    }

    private func confirmationToDeleteData(listedIn plan: RemovalPlan) throws -> DataDeletionConfirmation? {
        guard plan.deletesData else { return nil }
        let one = plan.profileData.count == 1
        console.line("")
        console.line(one ? "This profile data folder will be removed. It holds logins, history and bookmarks."
            : "These profile data folders will be removed. They hold logins, history and bookmarks.")
        plan.profileData.forEach { console.line("  \($0.profile.text)  \(size(of: $0))  \($0.folder.path)") }
        console.line(one ? "It goes to the Trash when macOS allows it. Otherwise it is deleted for good."
            : "They go to the Trash when macOS allows it. Otherwise they are deleted for good.")
        let question = "Type delete to remove \(one ? "it" : "them"), or anything else to stop: "
        guard hears("delete", after: question) else {
            throw TerminalStop("you did not type delete. Nothing was changed. "
                + "Run it without --delete-data to keep the data.")
        }
        return DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan)
    }

    private func size(of data: ProfileDataFolder) -> String {
        data.bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "size unknown"
    }

    private func report(_ done: RemovalResult, after plan: RemovalPlan) {
        plan.deletedForGood.filter { !done.notDeleted.contains($0) }.forEach { console.line("Deleted: \($0.path)") }
        done.notDeleted.forEach { console.line("Could not delete: \($0.path)") }
        if let reason = done.reasonTheRouterStays {
            console.line("The link router could not be removed: \(reason)")
        }
        done.removed.forEach(report)
    }

    private func report(_ item: RemovedItem) {
        switch item.outcome {
        case .alreadyGone:
            break
        case .changedSinceListed:
            console.line("Left alone, it changed since the list was made: \(item.place.path)")
        case .movedToTrash(let target):
            console.line("Moved to the Trash: \(item.place.path)")
            console.line("  It is now: \(target.path)")
        case .deletedForGood:
            console.line("Deleted for good, the Trash did not take it: \(item.place.path)")
        case .notRemoved:
            console.line("Could not remove: \(item.place.path)")
        }
    }

    private func sayWhatIsKept(in plan: RemovalPlan) {
        if !plan.keptData.isEmpty {
            console.line("Kept the profile data. It holds logins, history and bookmarks:")
            plan.keptData.forEach { console.line("  \($0.folder.path)") }
        }
        console.line("Empty the Trash to free the disk space.")
    }
}
