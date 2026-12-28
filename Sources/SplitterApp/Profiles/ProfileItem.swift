import Foundation
import SplitterCore

struct ProfileItem: Identifiable, Equatable {
    enum Status: Equatable {
        case updating
        case runningWithUpdateReady
        case running
        case updateReady

        var text: String {
            switch self {
            case .updating: return "Updating…"
            case .runningWithUpdateReady: return "Running. Restart to update."
            case .running: return "Running"
            case .updateReady: return "Update ready"
            }
        }
    }

    let summary: ProfileSummary
    var wasJustUpdated = false

    var id: String { summary.name.text }
    var name: ProfileName { summary.name }
    var browser: Browser { summary.browser }
    var title: String { hasOnlyItsData ? summary.name.text : browser.title(of: summary.name) }
    var isRunning: Bool { summary.isRunning }
    var canOpen: Bool { summary.isComplete }
    var canChangeIcon: Bool { !isMissing(.launcher) && !isMissing(.appCopy) }
    var canRestoreIcon: Bool { summary.icon != nil && !isMissing(.appCopy) && !isRunning }
    var canFixDockIcon: Bool { summary.dockOpensTheCopy && !isMissing(.launcher) }
    var canUpdate: Bool { canOpen && status == .updateReady }
    var needsRestart: Bool {
        canOpen && isRunning && status != .updating && (status == .runningWithUpdateReady || summary.iconIsLost)
    }
    var runsWithoutItsLauncher: Bool { summary.runsWithoutItsLauncher }
    var canRepair: Bool { repairFixesAWarning || canRestoreIcon }
    var repairSetsTheIcon: Bool { canRestoreIcon && (summary.iconIsLost || !repairFixesAWarning) }
    var repairFixesAWarning: Bool {
        runsWithoutItsLauncher || canFixDockIcon || (summary.iconIsLost && canRestoreIcon)
    }
    var hasOnlyItsData: Bool { summary.missingParts == [.launcher, .appCopy] }
    var fullVersion: String? { summary.isComplete ? summary.appVersion.map { "App version \($0)" } : nil }

    var detail: String {
        if hasOnlyItsData {
            return "Only its data is kept. Add a profile with this name to use it again."
        }
        guard summary.isComplete else {
            return "Incomplete. Missing: \(summary.missingParts.map(ProfileItem.name).joined(separator: ", "))."
        }
        return summary.appVersion.map { PlainText.version($0, of: browser) } ?? "\(browser.name) version unknown"
    }

    var status: Status? {
        switch (summary.copyState, isRunning) {
        case (.beingReplaced, _): return .updating
        case (.updateReady, true): return .runningWithUpdateReady
        case (.current, true): return .running
        case (.updateReady, false): return .updateReady
        case (.current, false): return nil
        }
    }

    var warnings: [String] {
        [launcherWarning, lostIconWarning, dockWarning].compactMap { $0 }
    }

    private var launcherWarning: String? {
        guard summary.runsWithoutItsLauncher else { return nil }
        return "\(browser.name) was started from its app copy without the launcher. It uses other data."
    }

    private var lostIconWarning: String? {
        guard summary.iconIsLost else { return nil }
        return isRunning ? "Its icon is missing. Quit it and open it again to get it back." : "Its icon is missing."
    }

    private var dockWarning: String? {
        summary.dockOpensTheCopy ? "The Dock icon opens the app copy, not the launcher." : nil
    }

    var repairHelp: String {
        let repairs = [
            runsWithoutItsLauncher ? "quit the \(browser.name) without the launcher" : nil,
            canFixDockIcon ? "make the Dock icon open the launcher" : nil,
            repairSetsTheIcon ? "set the icon again" : nil,
        ].compactMap { $0 }
        guard !repairs.isEmpty else { return "Nothing of \(title) can be repaired now" }
        return "Repair \(title): \(repairs.joined(separator: ", "))"
    }

    var updateHelp: String {
        "Update \(title) without opening it" + alsoQuits
    }

    var restartHelp: String {
        let reason = status == .runningWithUpdateReady ? "to update it" : "to get its icon back"
        return "Quit \(title) and open it again \(reason)" + alsoQuits
    }

    private var alsoQuits: String {
        runsWithoutItsLauncher ? ". This also quits the \(browser.name) without the launcher" : ""
    }

    var statusHelp: String? {
        guard status == .updateReady, case .updateReady(let version) = summary.copyState else { return nil }
        return "It takes \(PlainText.version(version, of: browser)) at its next start."
    }

    private func isMissing(_ part: ProfilePart) -> Bool {
        summary.missingParts.contains(part)
    }

    private static func name(of part: ProfilePart) -> String {
        switch part {
        case .launcher: return "the launcher"
        case .appCopy: return "the app copy"
        case .dataFolder: return "the data folder"
        }
    }
}
