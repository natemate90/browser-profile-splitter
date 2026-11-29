import Foundation
import SplitterCore

struct UninstallRunner {
    let uninstall: Uninstall
    let console: Console

    private var talk: RemovalTalk { RemovalTalk(console: console) }

    func run(deleteData: Bool, dryRun: Bool, assumeYes: Bool) throws {
        let plan = try uninstall.plan(deletingData: deleteData)
        show(plan)
        if dryRun { return console.line("Dry run. Nothing was changed.") }
        guard plan.reasonsThatStopIt.isEmpty else {
            throw TerminalStop("see the list above. Nothing was changed.")
        }
        guard assumeYes || talk.hears("yes", after: "Type yes to go on, or anything else to stop: ") else {
            throw TerminalStop("you did not type yes. Nothing was changed.")
        }
        let anotherBrowserIsTheDefault = try wordThatAnotherBrowserIsTheDefault(neededFor: plan)
        let confirmation = try confirmationToDeleteData(listedIn: plan)
        console.line("")
        let done = try uninstall.perform(plan, confirmation: confirmation,
                                         userSaysAnotherBrowserIsTheDefault: anotherBrowserIsTheDefault)
        report(done)
        console.line("")
        sayWhatIsKept(in: plan)
        guard done.problemCount == 0 else {
            throw TerminalStop("\(done.problemCount) item(s) could not be removed. See the lines above.")
        }
        console.line("Done.")
    }

    private func show(_ plan: UninstallPlan) {
        let kept = plan.keptData.map {
            "Profile data of \($0.profile.text), with its logins, history and bookmarks: \($0.folder.path)"
        }
        talk.list("Deleted for good:", deletedForGood(in: plan))
        talk.list("Moved to the Trash, or deleted for good when the Trash does not take it:",
                  plan.placesToRemove.map(\.path))
        talk.list("Kept:", kept + ["The regular Brave in /Applications and its own data. They are never touched."])
        talk.list("Left alone:", plan.leftAlone.map { "\($0.place.path) (\($0.reason))" })
        if plan.needsWordThatAnotherBrowserIsTheDefault {
            talk.list("Default browser:",
                      ["It could not be read. You are asked to confirm it before the router is removed."])
        }
        talk.list("This stops the run:", plan.reasonsThatStopIt)
        console.line("")
    }

    private func deletedForGood(in plan: UninstallPlan) -> [String] {
        let job = "The daily update run, the installed programs, its status files and its temp folder"
        let router = plan.routerApp.map { "The link router: \($0.path)" }
        let link = plan.routerFolderLink.map { "The link at \($0.path). Only the link goes, not what it points to." }
        return [job, plan.agentFile?.path, router, link].compactMap { $0 }
    }

    private func wordThatAnotherBrowserIsTheDefault(neededFor plan: UninstallPlan) throws -> Bool {
        guard plan.needsWordThatAnotherBrowserIsTheDefault else { return false }
        guard talk.hearsThatAnotherBrowserIsTheDefault() else {
            throw TerminalStop("the default browser was not confirmed. Nothing was changed.")
        }
        return true
    }

    private func confirmationToDeleteData(listedIn plan: UninstallPlan) throws -> DataDeletionConfirmation? {
        guard plan.deletesData else { return nil }
        console.line("")
        console.line("These profile data folders will be removed. They hold logins, history and bookmarks.")
        plan.profileData.forEach { console.line("  \($0.profile.text)  \(size(of: $0))  \($0.folder.path)") }
        console.line("They go to the Trash when macOS allows it. Otherwise they are deleted for good.")
        guard talk.hears("delete", after: "Type delete to remove them, or anything else to stop: ") else {
            throw TerminalStop("you did not type delete. Nothing was changed. "
                + "Run it without --delete-data to keep the data.")
        }
        return DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan)
    }

    private func size(of data: ProfileDataFolder) -> String {
        data.bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "size unknown"
    }

    private func report(_ done: Uninstalled) {
        if done.updateJobPiecesNotRemoved.isEmpty {
            console.line("Removed the daily update run and the installed programs.")
        } else {
            console.line("The daily update run could not be removed completely.")
            done.updateJobPiecesNotRemoved.forEach { console.line("Could not remove: \($0.path)") }
        }
        if done.routerWasRemoved { console.line("Removed the link router.") }
        if let reason = done.reasonTheRouterStays {
            console.line("The link router could not be removed: \(reason)")
        }
        done.removed.forEach(talk.report)
    }

    private func sayWhatIsKept(in plan: UninstallPlan) {
        if !plan.keptData.isEmpty {
            console.line("Kept the profile data. It holds logins, history and bookmarks:")
            plan.keptData.forEach { console.line("  \($0.folder.path)") }
        }
        console.line("Empty the Trash to free the disk space.")
    }
}
