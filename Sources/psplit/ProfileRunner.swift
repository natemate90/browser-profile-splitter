import Foundation
import SplitterCore

struct ProfileRunner {
    static let succeeded: Int32 = 0
    static let failed: Int32 = 1

    let profiles: Profiles
    let launcher: URL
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
        case .add(let name, let colour, let label, let logo, let assumeYes, let useExistingData, let browser):
            try add(ProfileWizard.Given(name: name, browser: browser, colour: colour, label: label, logo: logo,
                                        assumeYes: assumeYes, useExistingData: useExistingData))
        case .icon(let name, let colour, let label, let logo):
            try changeIcon(IconRequest(name: name, colour: colour, label: label), logoSource: logo)
        case .remove(let name, let deleteData, let dryRun, let assumeYes):
            try remove(name, deleteData: deleteData, dryRun: dryRun, assumeYes: assumeYes)
        case .list:
            try list()
        case .renew:
            try renewLaunchers()
        }
    }

    private func renewLaunchers() throws {
        let launchers = try profiles.renewLaunchers(with: launcher)
        launchers.renewed.forEach { console.line("Gave the new Launcher program to: \($0.path)") }
        launchers.leftAlone.forEach { console.line("Left alone, not a launcher made by the installer: \($0.path)") }
        console.line(launchers.renewed.isEmpty ? "There is no launcher to renew." : "Done.")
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
        let version = profile.appVersion ?? "an unknown version"
        return "\(profile.name.text)  \(profile.browser.name) \(version)\(profile.isRunning ? ", running" : "")"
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
        let added = try profiles.add(request, launcher: launcher)
        let title = added.browser.title(of: added.name)
        if let reason = added.reasonTheIconWasNotMade {
            console.warning("The icon could not be made: \(reason)")
            console.line("The profile is set up, but its icon could not be made. It has \(added.browser.name)'s own icon.")
            console.line("Try again later with: psplit profile icon \"\(added.name.text)\" "
                + "--colour \"\(request.colour.text)\" --label \"\(added.label.text)\"")
        }
        if !added.wasOpened {
            console.line("The profile could not be opened from here. Open it yourself: \(added.launcher.path)")
        }
        console.line("")
        guard !request.usesExistingData else {
            return console.line("\(title) is set up around its existing data: \(added.dataFolder.path)")
        }
        console.line("\(title) is set up.")
        guard added.browser == .brave else { return }
        console.line("One step is left for you. In the new Brave window, open Settings, then Sync.")
        console.line("Join your sync chain there with your sync code.")
    }

    private func changeIcon(_ request: IconRequest, logoSource: String?) throws {
        var request = request
        request.logo = try logoSource.map { .replace(try usableLogo(from: $0)) } ?? .keep
        try profiles.changeIcon(request, launcher: launcher)
        console.line("Done. Open \(profiles.browser(of: request.name).title(of: request.name)) to see the new icon.")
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
        try RemovalRunner(console: console).run(plan, dryRun: dryRun, assumeYes: assumeYes) { confirmation, _ in
            try profiles.remove(plan, confirmation: confirmation)
        }
    }
}
