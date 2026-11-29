import Foundation
import SplitterCore

struct ProfileRunner {
    static let succeeded: Int32 = 0
    static let failed: Int32 = 1

    let profiles: Profiles
    let console: Console

    func run(_ command: ProfileCommand) -> Int32 {
        do {
            try perform(command)
            return ProfileRunner.succeeded
        } catch {
            console.warning("Stopped: \(error.localizedDescription)")
            return ProfileRunner.failed
        }
    }

    private func perform(_ command: ProfileCommand) throws {
        switch command {
        case .add(let name, let colour, let label, let logo, let assumeYes):
            try add(ProfileWizard.Given(name: name, colour: colour, label: label, logo: logo, assumeYes: assumeYes))
        case .icon(let name, let colour, let label, let logo):
            try changeIcon(IconRequest(name: name, colour: colour, label: label), logoSource: logo)
        case .remove(let name, let deleteData, let dryRun, let assumeYes):
            try remove(name, deleteData: deleteData, dryRun: dryRun, assumeYes: assumeYes)
        case .list:
            try list()
        }
    }

    private func list() throws {
        let summaries = try profiles.list()
        if summaries.isEmpty { console.line("No profile is set up.") }
        summaries.map(line).forEach(console.line)
    }

    private func line(for profile: ProfileSummary) -> String {
        guard profile.isComplete else {
            let missing = profile.missingParts.map(name).joined(separator: ", ")
            return "\(profile.name.text)  incomplete, without \(missing)"
        }
        let version = profile.braveVersion ?? "an unknown version"
        return "\(profile.name.text)  Brave \(version)\(profile.isRunning ? ", running" : "")"
    }

    private func name(of part: ProfilePart) -> String {
        switch part {
        case .launcher: return "launcher"
        case .appCopy: return "app copy"
        case .dataFolder: return "data folder"
        }
    }

    private func add(_ given: ProfileWizard.Given) throws {
        let request = try ProfileWizard(profiles: profiles, console: console).request(from: given)
        let added = try profiles.add(request)
        if let reason = added.reasonTheIconWasNotMade {
            console.warning("The icon could not be made: \(reason)")
            console.line("The profile is set up, but its icon could not be made. It has Brave's own icon.")
            console.line("Try again later with: psplit profile icon \"\(added.name.text)\" "
                + "--colour \"\(request.colour.text)\" --label \"\(added.label.text)\"")
        }
        if !added.wasOpened {
            console.line("The profile could not be opened from here. Open it yourself: \(added.launcher.path)")
        }
        console.line("")
        console.line("Brave \(added.name.text) is set up.")
        console.line("One step is left for you. In the new Brave window, open Settings, then Sync.")
        console.line("Join your sync chain there with your sync code.")
    }

    private func changeIcon(_ request: IconRequest, logoSource: String?) throws {
        var request = request
        request.newLogo = try logoSource.map(usableLogo)
        try profiles.changeIcon(request)
        console.line("Done. Open Brave \(request.name.text) to see the new icon.")
    }

    private func usableLogo(from source: String) throws -> Logo {
        do {
            switch try profiles.findLogo(source) {
            case .found(let logo): return logo
            case .nothingSuitable(let reason): throw TerminalStop(reason)
            }
        } catch {
            throw TerminalStop("the logo \"\(source)\" cannot be used: \(error.localizedDescription)")
        }
    }

    private func remove(_ name: ProfileName, deleteData: Bool, dryRun: Bool, assumeYes: Bool) throws {
        let plan = try profiles.removalPlan(for: name, deletingData: deleteData)
        show(plan)
        if dryRun { return console.line("Dry run. Nothing was changed.") }
        guard plan.reasonsThatStopIt.isEmpty else {
            throw TerminalStop("see the list above. Nothing was changed.")
        }
        if plan.hasNothingToRemove { return console.line("There is nothing to remove.") }
        guard assumeYes || hears("yes", after: "Type yes to go on, or anything else to stop: ") else {
            throw TerminalStop("you did not type yes. Nothing was changed.")
        }
        let confirmation = try confirmationToDeleteData(listedIn: plan)
        console.line("")
        let removed = try profiles.remove(plan, confirmation: confirmation)
        removed.forEach(report)
        console.line("")
        sayWhatIsKept(in: plan)
        let problems = removed.filter(\.outcome.isProblem).count
        guard problems == 0 else {
            throw TerminalStop("\(problems) item(s) could not be removed. See the lines above.")
        }
        console.line("Done.")
    }

    private func hears(_ word: String, after question: String) -> Bool {
        guard console.isAtTerminal else {
            console.line("There is no terminal to ask at.")
            return false
        }
        return console.hears(word, after: question)
    }

    private func confirmationToDeleteData(listedIn plan: RemovalPlan) throws -> DataDeletionConfirmation? {
        guard plan.deletesData, let folder = plan.dataFolder else { return nil }
        console.line("")
        console.line("This profile data folder will be removed. It holds logins, history and bookmarks.")
        console.line("  \(plan.profile.text)  \(size(of: plan))  \(folder.path)")
        console.line("It goes to the Trash when macOS allows it. Otherwise it is deleted for good.")
        guard hears("delete", after: "Type delete to remove it, or anything else to stop: ") else {
            throw TerminalStop("you did not type delete. Nothing was changed. "
                + "Run it without --delete-data to keep the data.")
        }
        return DataDeletionConfirmation(userConfirmedDeletingTheDataListedIn: plan)
    }

    private func size(of plan: RemovalPlan) -> String {
        plan.dataBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "size unknown"
    }

    private func show(_ plan: RemovalPlan) {
        let kept = plan.keptDataFolder.map {
            "Profile data of \(plan.profile.text), with its logins, history and bookmarks: \($0.path)"
        }
        list("Moved to the Trash, or deleted for good when the Trash does not take it:", plan.placesToRemove.map(\.path))
        list("Kept:", [kept, "The regular Brave in /Applications and its own data. They are never touched."].compactMap { $0 })
        list("Left alone:", plan.leftAlone.map { "\($0.place.path) (\($0.reason))" })
        list("This stops the run:", plan.reasonsThatStopIt)
        console.line("")
    }

    private func list(_ title: String, _ lines: [String]) {
        guard !lines.isEmpty else { return }
        console.line("")
        console.line(title)
        lines.forEach { console.line("  \($0)") }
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
        if let kept = plan.keptDataFolder {
            console.line("Kept the profile data. It holds logins, history and bookmarks:")
            console.line("  \(kept.path)")
        }
        console.line("Empty the Trash to free the disk space.")
    }
}
