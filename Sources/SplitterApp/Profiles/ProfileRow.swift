import Foundation
import SplitterCore

struct ProfileRow: Identifiable, Equatable {
    let summary: ProfileSummary

    var id: String { summary.name.text }
    var name: ProfileName { summary.name }
    var title: String { "Brave \(summary.name.text)" }
    var isRunning: Bool { summary.isRunning }
    var canOpen: Bool { summary.isComplete }
    var canChangeIcon: Bool { !isMissing(.launcher) && !isMissing(.appCopy) }
    var hasOnlyItsData: Bool { summary.missingParts == [.launcher, .appCopy] }

    var detail: String {
        if hasOnlyItsData {
            return "Only its data is kept. Add a profile with this name to use it again."
        }
        guard summary.isComplete else {
            return "Incomplete. Missing: \(summary.missingParts.map(ProfileRow.name).joined(separator: ", "))."
        }
        return summary.braveVersion.map { "Brave \($0)" } ?? "Brave version unknown"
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
