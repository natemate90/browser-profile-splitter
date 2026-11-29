import Foundation
import SplitterCore

struct AutoupdateRunner {
    let updates: Updates
    let programs: ShippedPrograms
    let console: Console

    func run(_ command: AutoupdateCommand) throws {
        switch command {
        case .on: try turnOn()
        case .off: try turnOff()
        case .status: try showState()
        }
    }

    private func turnOn() throws {
        let done = try updates.turnOn(installing: programs)
        done.programs.forEach { console.line("Installed: \($0.path)") }
        done.launchers.renewed.forEach { console.line("Gave the new Launcher program to: \($0.path)") }
        done.launchers.leftAlone.forEach { console.line("Left alone, not a launcher made by the installer: \($0.path)") }
        if done.replacedTheBashUpdater {
            console.line("Replaced the old daily run of brave-profile-update.sh and removed that script.")
        }
        if let script = done.bashUpdaterLeftBehind {
            console.warning("Could not remove the old script \(script.path). You can delete it by hand.")
        }
        console.line("Installed the daily run. It checks at \(Updates.dailyRunTime) each day and at login.")
        console.line("macOS shows a \"background item added\" notice for psplit. That is expected.")
        console.line("A first check is running now. Its result goes to \(done.statusFile.path)")
    }

    private func turnOff() throws {
        let done = try updates.turnOff()
        console.line(done.jobWasLoaded ? "Stopped the daily run." : "The daily run was not loaded.")
        done.notRemoved.forEach { console.warning("Could not remove \($0.path). Restart the Mac, then delete it by hand.") }
        console.line("Removed the daily run, the installed programs and the notices.")
        console.line("Kept: the master in \(done.keptMaster.path), the result of the last check "
            + "and the log \(done.keptLog.path)")
        console.line("Profiles keep using the master until you delete that folder by hand.")
        guard done.notRemoved.isEmpty else {
            throw TerminalStop("\(done.notRemoved.count) item(s) could not be removed. See the lines above.")
        }
    }

    private func showState() throws {
        let state = try updates.state(comparedWith: programs)
        console.line("Daily run: \(jobText(state))")
        console.line("Last check: \(checkText(state))")
        console.line("Last success: \(state.lastSuccess.map(readable) ?? "never")")
        console.line("Latest Brave: \(state.latestVersion ?? "not known yet")")
        console.line("Master: \(state.masterVersion ?? "none yet")")
        guard state.installedUpdater == .psplit, !state.installedPartsAreCurrent else { return }
        console.line("These installed parts differ from this psplit. Run: psplit autoupdate on")
        state.installedPartsThatDiffer.forEach { console.line("  \($0.path)") }
    }

    private func jobText(_ state: UpdatesState) -> String {
        switch (state.jobIsLoaded, state.installedUpdater) {
        case (true, .psplit?): return "on"
        case (true, .bashScript?): return "on, still run by the old script brave-profile-update.sh"
        case (true, nil): return "on, but its updater program is missing. Run: psplit autoupdate on"
        case (false, nil): return "off"
        case (false, _?): return "off, but an updater is installed. Run: psplit autoupdate on"
        }
    }

    private func checkText(_ state: UpdatesState) -> String {
        guard let time = state.lastCheck, let result = state.lastResult else { return "never" }
        switch result {
        case .succeeded: return "\(readable(time)), succeeded. \(state.lastMessage)"
        case .failed: return "\(readable(time)), failed: \(state.lastMessage)"
        case .couldNotReachBrave: return "\(readable(time)), \(state.lastMessage)"
        }
    }

    private func readable(_ time: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: time)
    }
}
