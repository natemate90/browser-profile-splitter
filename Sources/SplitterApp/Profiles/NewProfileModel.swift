import Foundation
import SplitterCore

@MainActor
final class NewProfileModel: ObservableObject, Identifiable {
    static let usualColour = IconColour(red: 0.2, green: 0.4, blue: 0.8)

    @Published var name = ""
    @Published var browser = Browser.brave
    @Published private(set) var browsers: [Browser] = [.brave]
    @Published var colour = NewProfileModel.usualColour
    @Published var label = ""
    @Published var usesKeptData = false
    @Published private(set) var keptData: URL?
    @Published private(set) var storedLogo: URL?
    @Published private(set) var nameProblem: String?
    @Published private(set) var checkedName: String?

    let logoPicker: LogoPickerModel
    let activity: Activity
    private let services: Services

    init(services: Services, longWork: LongWork) {
        self.services = services
        logoPicker = LogoPickerModel(services: services)
        activity = Activity(longWork: longWork)
    }

    var profileName: ProfileName? { ProfileName(name) }
    var usualLabel: String { profileName.map { IconLabel(startOf: $0).text } ?? "" }

    var labelProblem: String? {
        label.isEmpty || IconLabel(label) != nil ? nil : "The \(IconLabel.rule)"
    }

    var canAdd: Bool {
        let nameIsFree = profileName != nil && checkedName == name && nameProblem == nil
        let dataIsSettled = keptData == nil || usesKeptData
        return nameIsFree && labelProblem == nil && dataIsSettled && !activity.isBusy
    }

    var request: NewProfile? {
        guard canAdd, let profileName else { return nil }
        return NewProfile(name: profileName, browser: browser, colour: colour, label: IconLabel(label),
                          newLogo: storedLogo == nil ? logoPicker.logo : nil,
                          usesExistingData: keptData != nil && usesKeptData)
    }

    func lookForBrowsers() async {
        let services = services
        guard let found = try? await Blocking.run({ try services.profiles { _ in }.browsersToChoose() }) else { return }
        browsers = found
        if !found.contains(browser) { browser = .brave }
    }

    func checkName() async {
        let typed = name
        forgetLastCheck()
        guard !typed.isEmpty else { return }
        guard let profile = ProfileName(typed) else {
            nameProblem = "The \(ProfileName.rule)"
            return
        }
        let services = services
        do {
            let facts = try await Blocking.run { try NewProfileModel.facts(about: profile, services) }
            guard typed == name else { return }
            (keptData, storedLogo) = facts
        } catch {
            guard typed == name else { return }
            nameProblem = PlainText.sentence(error)
        }
        checkedName = typed
    }

    func add() async -> AddedProfile? {
        guard let request else { return nil }
        let services = services
        return await activity.run("Adding \(request.browser.title(of: request.name))") { messages, _ in
            try services.profiles(messages).add(request, launcher: services.shipped.launcher)
        }
    }

    private nonisolated static func facts(about profile: ProfileName,
                                          _ services: Services) throws -> (kept: URL?, logo: URL?) {
        let profiles = services.profiles { _ in }
        let isSetUp = try profiles.list().contains { $0.name == profile && !ProfileItem(summary: $0).hasOnlyItsData }
        guard !isSetUp else {
            throw PlainProblem("A profile named \"\(profile.text)\" already exists. Choose another name, "
                + "or remove that profile first.")
        }
        let kept = try profiles.dataKeptWithoutProfile(named: profile)
        try profiles.requireNoProfile(named: profile, usingExistingData: kept != nil)
        return (kept, try profiles.storedLogo(of: profile))
    }

    private func forgetLastCheck() {
        checkedName = nil
        nameProblem = nil
        keptData = nil
        storedLogo = nil
        usesKeptData = false
    }
}
