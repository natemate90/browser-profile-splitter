import Foundation
import SplitterCore

@MainActor
final class IconEditModel: ObservableObject, Identifiable {
    @Published var colour: IconColour
    @Published var label: String
    @Published var removesLogo = false
    @Published private(set) var isRunning: Bool

    let profile: ProfileName
    let hasLogo: Bool
    let core: Core
    let logoPicker: LogoPickerModel
    let activity = Activity()

    init(row: ProfileRow, core: Core) {
        profile = row.name
        colour = row.summary.colour ?? NewProfileModel.usualColour
        label = (row.summary.label ?? IconLabel(startOf: row.name)).text
        hasLogo = row.summary.hasLogo
        isRunning = row.isRunning
        self.core = core
        logoPicker = LogoPickerModel(core: core)
    }

    var labelProblem: String? {
        IconLabel(label) != nil ? nil : "The \(IconLabel.rule)"
    }

    var canSave: Bool { labelProblem == nil && !activity.isBusy }

    var request: IconRequest {
        IconRequest(name: profile, colour: colour, label: IconLabel(label), logo: logoChange)
    }

    func save() async -> Bool {
        let (core, request) = (core, request)
        let isSaved = await activity.run { messages, _ in
            try core.profiles(messages).changeIcon(request, launcher: core.shipped.launcher)
            return true
        } ?? false
        if !isSaved { await lookWhetherItRuns() }
        return isSaved
    }

    func quitSaveAndReopen() async -> Bool {
        let (core, request) = (core, request)
        let isSaved = await activity.run { messages, _ in
            let profiles = core.profiles(messages)
            try profiles.quit(request.name)
            do {
                try profiles.changeIcon(request, launcher: core.shipped.launcher)
            } catch {
                try? profiles.open(request.name)
                throw error
            }
            try profiles.open(request.name)
            return true
        } ?? false
        await lookWhetherItRuns()
        return isSaved
    }

    private var logoChange: LogoChange {
        if let logo = logoPicker.logo { return .replace(logo) }
        return removesLogo ? .remove : .keep
    }

    private func lookWhetherItRuns() async {
        let (profiles, profile) = (core.profiles { _ in }, profile)
        guard case .success(let summaries) = await Background.result(of: profiles.list) else { return }
        isRunning = summaries.first { $0.name == profile }?.isRunning ?? false
    }
}
