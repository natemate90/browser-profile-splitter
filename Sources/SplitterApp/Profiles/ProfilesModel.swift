import Foundation
import SplitterCore

@MainActor
final class ProfilesModel: ObservableObject {
    @Published private(set) var rows: [ProfileRow] = []
    @Published private(set) var hasLoaded = false
    @Published var notice: String?

    let core: Core
    let activity = Activity()

    init(core: Core) {
        self.core = core
    }

    func row(named id: ProfileRow.ID?) -> ProfileRow? {
        rows.first { $0.id == id }
    }

    func refresh() async {
        let profiles = core.profiles { _ in }
        switch await Background.result(of: profiles.list) {
        case .success(let summaries):
            rows = summaries.map(ProfileRow.init)
        case .failure(let error):
            activity.problem = PlainText.sentence(error)
        }
        hasLoaded = true
    }

    func open(_ name: ProfileName) async {
        let core = core
        _ = await activity.run { messages, _ in try core.profiles(messages).open(name) }
        await refresh()
    }

    func noteAdded(_ added: AddedProfile, usingKeptData: Bool) async {
        notice = ProfilesModel.notice(after: added, usingKeptData: usingKeptData)
        await refresh()
    }

    static func notice(after added: AddedProfile, usingKeptData: Bool) -> String {
        var sentences = ["Brave \(added.name.text) is set up."]
        if let reason = added.reasonTheIconWasNotMade {
            sentences.append("Its icon could not be made, so it has Brave's own icon: \(reason)")
        }
        if !added.wasOpened {
            sentences.append("It could not be opened from here. Open it yourself.")
        }
        sentences.append(usingKeptData
            ? "It uses the data that was still there."
            : "In the new Brave window, open Settings, then Sync, and join your sync chain.")
        return sentences.joined(separator: " ")
    }
}
