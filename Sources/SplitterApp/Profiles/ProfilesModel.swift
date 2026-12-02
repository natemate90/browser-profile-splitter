import AppKit
import SplitterCore

@MainActor
final class ProfilesModel: ObservableObject {
    @Published private(set) var items: [ProfileItem] = []
    @Published private(set) var icons: [ProfileItem.ID: NSImage] = [:]
    @Published private(set) var hasLoaded = false
    @Published var selection: ProfileItem.ID?
    @Published var notice: String?
    @Published var newProfile: NewProfileModel?
    @Published var iconEdit: IconEditModel?
    @Published var removal: RemovalModel?

    let services: Services
    let longWork: LongWork
    let activity: Activity

    init(services: Services, longWork: LongWork) {
        self.services = services
        self.longWork = longWork
        activity = Activity(longWork: longWork)
    }

    var selected: ProfileItem? { item(named: selection) }
    var hasProfile: Bool { items.contains { !$0.hasOnlyItsData } }

    func item(named id: ProfileItem.ID?) -> ProfileItem? {
        items.first { $0.id == id }
    }

    func refresh() async {
        let services = services
        let found = await activity.read { () -> ([ProfileItem], [ProfileItem.ID: NSImage]) in
            let items = try services.profiles { _ in }.list().map(ProfileItem.init)
            let icons = items.compactMap { item in item.summary.icon.flatMap(NSImage.init).map { (item.id, $0) } }
            return (items, Dictionary(uniqueKeysWithValues: icons))
        }
        if let found { (items, icons) = found }
        hasLoaded = true
    }

    func open(_ item: ProfileItem) async {
        guard item.canOpen else { return }
        let (services, name) = (services, item.name)
        _ = await activity.run("Opening \(item.title)") { messages, _ in
            try services.profiles(messages).open(name)
            return true
        }
        await refresh()
    }

    func startAdding() {
        notice = nil
        newProfile = NewProfileModel(services: services, longWork: longWork)
    }

    func startChangingIcon(of item: ProfileItem) {
        guard item.canChangeIcon else { return }
        notice = nil
        iconEdit = IconEditModel(item: item, services: services, longWork: longWork)
    }

    func startRemoving(_ item: ProfileItem) {
        notice = nil
        removal = RemovalModel(of: .profile(item.name, item.browser), services: services, longWork: longWork)
    }

    func profileWasAdded(_ added: AddedProfile, usingKeptData: Bool) async {
        notice = ProfilesModel.notice(after: added, usingKeptData: usingKeptData)
        await refresh()
        selection = added.name.text
    }

    static func notice(after added: AddedProfile, usingKeptData: Bool) -> String {
        var sentences = ["\(added.browser.title(of: added.name)) is set up."]
        if let reason = added.reasonTheIconWasNotMade {
            sentences.append("Its icon could not be made, so it has \(added.browser.name)'s own icon: \(reason)")
        }
        if !added.wasOpened {
            sentences.append("It could not be opened from here. Open it yourself.")
        }
        if usingKeptData {
            sentences.append("It uses the data that was still there.")
        } else if added.browser == .brave {
            sentences.append("In the new Brave window, open Settings, then Sync, and join your sync chain.")
        }
        return sentences.joined(separator: " ")
    }
}
