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
    @Published var welcomeTurnsDailyCheckOn = true

    let services: Services
    let longWork = LongWork()
    let profiles: ProfilesModel
    let links: LinksModel
    let updates: UpdatesModel
    let installedParts: InstalledPartsModel
    let appRelease: AppReleaseModel

    init(services: Services) {
        self.services = services
        profiles = ProfilesModel(services: services, longWork: longWork)
        links = LinksModel(services: services, longWork: longWork)
        updates = UpdatesModel(services: services, longWork: longWork)
        installedParts = InstalledPartsModel(services: services, longWork: longWork)
        appRelease = AppReleaseModel(services: services)
    }

    var showsMainWindow: Bool { screen == .main }

    func start() async {
        await refresh()
        chooseScreen()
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
        chooseScreen()
    }

    func profileWasAdded(_ added: AddedProfile, usingKeptData: Bool) async {
        await profiles.profileWasAdded(added, usingKeptData: usingKeptData)
        await refresh()
        pane = .profiles
        screen = .main
    }

    func startAddingProfile() async {
        pane = .profiles
        if screen == .welcome && welcomeTurnsDailyCheckOn && !updates.dailyCheckIsOn {
            await updates.setDailyCheck(true)
            guard updates.dailyCheckIsOn else { return }
        }
        profiles.startAdding()
    }

    func checkForUpdates() async {
        screen = .main
        pane = .updates
        await updates.checkNow()
    }

    private func chooseScreen() {
        screen = profiles.activity.problem == nil && !profiles.hasProfile ? .welcome : .main
    }
}
