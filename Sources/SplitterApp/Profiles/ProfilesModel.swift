import AppKit
import SplitterCore

@MainActor
final class ProfilesModel: ObservableObject {
    static let timeUpdatedShows: TimeInterval = 60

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
    private let now: () -> Date
    private var timesOfUpdates: [ProfileItem.ID: Date] = [:]

    init(services: Services, longWork: LongWork, now: @escaping () -> Date = Date.init) {
        self.services = services
        self.longWork = longWork
        self.now = now
        activity = Activity(longWork: longWork)
    }

    var selected: ProfileItem? { item(named: selection) }
    var hasProfile: Bool { items.contains { !$0.hasOnlyItsData } }

    func item(named id: ProfileItem.ID?) -> ProfileItem? {
        items.first { $0.id == id }
    }

    func refresh() async {
        let (services, shown, shownIcons) = (services, items, icons)
        let found = await activity.read { () -> ([ProfileSummary], [ProfileItem.ID: NSImage]) in
            let summaries = try services.profiles { _ in }.list()
            return (summaries, ProfilesModel.pictures(of: summaries, keeping: shownIcons, shownFor: shown))
        }
        if let found { show(found.0, with: found.1) }
        if !hasLoaded { hasLoaded = true }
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

    func restoreIcon(of item: ProfileItem) async {
        guard item.canRestoreIcon else { return }
        notice = nil
        let (services, name) = (services, item.name)
        let isRestored = await activity.run("Restoring the icon of \(item.title)") { messages, _ in
            try services.profiles(messages).restoreIcon(name)
            return true
        } ?? false
        await refresh()
        if isRestored { notice = ProfilesModel.notice(afterRestoringTheIconOf: item) }
    }

    func fixDockIcon(of item: ProfileItem) async {
        guard item.canFixDockIcon else { return }
        notice = nil
        let (services, name) = (services, item.name)
        let isFixed = await activity.run("Fixing the Dock icon of \(item.title)") { messages, _ in
            try services.profiles(messages).fixDockIcon(name)
            return true
        } ?? false
        await refresh()
        if isFixed { notice = ProfilesModel.notice(afterFixingTheDockIconOf: item) }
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

    static func notice(afterRestoringTheIconOf item: ProfileItem) -> String {
        "The icon of \(item.title) was set again."
    }

    static func notice(afterFixingTheDockIconOf item: ProfileItem) -> String {
        "The Dock icon of \(item.title) now opens its launcher."
    }

    nonisolated private static func pictures(of summaries: [ProfileSummary], keeping icons: [ProfileItem.ID: NSImage],
                                             shownFor shown: [ProfileItem]) -> [ProfileItem.ID: NSImage] {
        let pictures = summaries.compactMap { summary -> (ProfileItem.ID, NSImage)? in
            let id = summary.name.text
            let dateOfShown = shown.first { $0.id == id }?.summary.iconChanged
            let isLoaded = summary.iconChanged == dateOfShown
            let picture = isLoaded ? icons[id] : summary.icon.flatMap { NSImage(contentsOf: $0) }
            return picture.map { (id, $0) }
        }
        return Dictionary(uniqueKeysWithValues: pictures)
    }

    private func show(_ summaries: [ProfileSummary], with pictures: [ProfileItem.ID: NSImage]) {
        let time = now()
        noteUpdates(in: summaries, at: time)
        let found = summaries.map { ProfileItem(summary: $0, wasJustUpdated: timesOfUpdates[$0.name.text] != nil) }
        if found != items { items = found }
        if pictures != icons { icons = pictures }
    }

    private func noteUpdates(in summaries: [ProfileSummary], at time: Date) {
        for summary in summaries {
            let id = summary.name.text
            guard let shown = item(named: id), summary.hasNewerCopy(than: shown.summary) else { continue }
            timesOfUpdates[id] = time
        }
        timesOfUpdates = timesOfUpdates.filter { time.timeIntervalSince($0.value) < ProfilesModel.timeUpdatedShows }
    }
}
