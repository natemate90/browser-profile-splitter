import Foundation
import SplitterCore

@MainActor
final class AppModel: ObservableObject {
    enum Screen: Equatable {
        case loading
        case welcome
        case main
    }

    @Published private(set) var screen = Screen.loading
    @Published var pane: Pane? = .profiles

    let core: Core
    let profiles: ProfilesModel
    let links: LinksModel
    let updates: UpdatesModel
    let installedParts: InstalledPartsModel

    init(core: Core) {
        self.core = core
        profiles = ProfilesModel(core: core)
        links = LinksModel(core: core)
        updates = UpdatesModel(core: core)
        installedParts = InstalledPartsModel(core: core)
    }

    func start() async {
        await refresh()
        screen = AppModel.firstScreen(profilesWereRead: profiles.activity.problem == nil, rows: profiles.rows)
    }

    func refresh() async {
        await profiles.refresh()
        await updates.refresh()
        await links.refresh()
        await installedParts.refresh()
    }

    func showMainWindow() {
        screen = .main
    }

    func showWelcomeAgain() async {
        await refresh()
        screen = AppModel.firstScreen(profilesWereRead: profiles.activity.problem == nil, rows: profiles.rows)
    }

    static func firstScreen(profilesWereRead: Bool, rows: [ProfileRow]) -> Screen {
        let hasProfile = rows.contains { !$0.hasOnlyItsData }
        return profilesWereRead && !hasProfile ? .welcome : .main
    }
}
