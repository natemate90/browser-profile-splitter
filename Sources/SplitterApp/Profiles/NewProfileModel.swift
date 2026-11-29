import Foundation
import SplitterCore

@MainActor
final class NewProfileModel: ObservableObject {
    static let usualColour = IconColour(red: 0.2, green: 0.4, blue: 0.8)

    @Published var name = ""
    @Published var colour = NewProfileModel.usualColour
    @Published var label = ""
    @Published var usesKeptData = false
    @Published private(set) var keptData: URL?
    @Published private(set) var storedLogo: URL?
    @Published private(set) var nameProblem: String?
    @Published private(set) var checkedName: String?

    let core: Core
    let logoPicker: LogoPickerModel
    let activity = Activity()

    init(core: Core) {
        self.core = core
        logoPicker = LogoPickerModel(core: core)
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
        return NewProfile(name: profileName, colour: colour, label: IconLabel(label),
                          newLogo: storedLogo == nil ? logoPicker.logo : nil,
                          usesExistingData: keptData != nil && usesKeptData)
    }

    func checkName() async {
        let typed = name
        forgetLastCheck()
        guard !typed.isEmpty else { return }
        guard let profile = ProfileName(typed) else {
            nameProblem = "The \(ProfileName.rule)"
            return
        }
        let profiles = core.profiles { _ in }
        let result = await Background.result { () -> (kept: URL?, logo: URL?) in
            let kept = try profiles.dataKeptWithoutProfile(named: profile)
            try profiles.requireNoProfile(named: profile, usingExistingData: kept != nil)
            return (kept, try profiles.storedLogo(of: profile))
        }
        guard typed == name else { return }
        switch result {
        case .success(let found):
            keptData = found.kept
            storedLogo = found.logo
        case .failure(let error):
            nameProblem = PlainText.sentence(error)
        }
        checkedName = typed
    }

    func add() async -> AddedProfile? {
        guard let request else { return nil }
        let core = core
        return await activity.run { messages, _ in
            try core.profiles(messages).add(request, launcher: core.shipped.launcher)
        }
    }

    private func forgetLastCheck() {
        checkedName = nil
        nameProblem = nil
        keptData = nil
        storedLogo = nil
        usesKeptData = false
    }
}
