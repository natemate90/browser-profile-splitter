import Foundation
import SplitterCore

struct ProfileItem: Identifiable, Equatable {
    let summary: ProfileSummary

    var id: String { summary.name.text }
    var name: ProfileName { summary.name }
    var browser: Browser { summary.browser }
    var title: String { hasOnlyItsData ? summary.name.text : browser.title(of: summary.name) }
    var isRunning: Bool { summary.isRunning }
    var canOpen: Bool { summary.isComplete }
    var canChangeIcon: Bool { !isMissing(.launcher) && !isMissing(.appCopy) }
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
