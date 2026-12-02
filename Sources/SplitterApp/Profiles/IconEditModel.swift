import Foundation
import SplitterCore

@MainActor
final class IconEditModel: ObservableObject, Identifiable {
    @Published var colour: IconColour
    @Published var label: String
    @Published var removesLogo = false
    @Published private(set) var isRunning: Bool

    let profile: ProfileName
    let profileTitle: String
    let hasLogo: Bool
    let logoPicker: LogoPickerModel
    let activity: Activity
    private let services: Services

    init(item: ProfileItem, services: Services, longWork: LongWork) {
        profile = item.name
        profileTitle = item.title
        colour = item.summary.colour ?? NewProfileModel.usualColour
        label = (item.summary.label ?? IconLabel(startOf: item.name)).text
        hasLogo = item.summary.hasLogo
        isRunning = item.isRunning
        self.services = services
        logoPicker = LogoPickerModel(services: services)
        activity = Activity(longWork: longWork)
    }

    var title: String { "Icon of \(profileTitle)" }
    var buttonTitle: String { isRunning ? "Quit and Reopen \(profileTitle)" : "Save" }
    var canSave: Bool { labelProblem == nil && !activity.isBusy }

    var labelProblem: String? {
        IconLabel(label) != nil ? nil : "The \(IconLabel.rule)"
    }

    var request: IconRequest {
        IconRequest(name: profile, colour: colour, label: IconLabel(label), logo: logoChange)
    }

    func save() async -> Bool {
        let (services, request) = (services, request)
        let isSaved = await activity.run("Changing the icon of \(profileTitle)") { messages, _ in
            try services.profiles(messages).changeIcon(request, launcher: services.shipped.launcher)
            return true
        } ?? false
        if !isSaved { await lookWhetherItRuns() }
        return isSaved
    }

    func quitSaveAndReopen() async -> Bool {
        let (services, request) = (services, request)
        let isSaved = await activity.run("Changing the icon of \(profileTitle)") { messages, _ in
            let profiles = services.profiles(messages)
            try profiles.quit(request.name)
            do {
                try profiles.changeIcon(request, launcher: services.shipped.launcher)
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
        let (services, profile) = (services, profile)
        guard let summaries = try? await Blocking.run({ try services.profiles { _ in }.list() }) else { return }
        isRunning = summaries.first { $0.name == profile }?.isRunning ?? false
    }
}
