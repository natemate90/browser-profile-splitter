import Foundation
import SplitterCore

@MainActor
final class LinksModel: ObservableObject {
    struct Settings: Equatable {
        var switcherSeconds = RouterSettings.usualSwitcherSeconds
        var order: [ProfileName] = []
        var defaultProfile: ProfileName?
    }

    static let stepsAfterInstalling = "The link router is installed. Click \"Make Default…\" and confirm the question "
        + "macOS asks. At the first link, macOS asks once if the router may control Brave Browser. Allow it."

    @Published private(set) var state: RouterState?
    @Published private(set) var settings = Settings()
    @Published var isAskingWhetherAnotherBrowserIsTheDefault = false
    @Published var notice: String?

    let core: Core
    let activity = Activity()

    init(core: Core) {
        self.core = core
    }

    var isInstalled: Bool { state?.isInstalled ?? false }
    var isDefaultBrowser: Bool { state?.defaultBrowser == .router }

    var statusText: String {
        guard let state else { return "" }
        guard state.isInstalled else { return "Not installed" }
        return state.isRunning ? "Installed and running" : "Installed. It starts at the next link."
    }

    var defaultBrowserText: String {
        switch state?.defaultBrowser {
        case .router?: return "Brave Link Router"
        case .anotherBrowser?: return "Another browser"
        case .unknown?: return "macOS did not say"
        case nil: return ""
        }
    }

    var switcherChoices: [Double] {
        let usual = stride(from: 0.0, through: 5.0, by: 0.5)
        return Set(usual).union([settings.switcherSeconds]).sorted()
    }

    static func switcherText(for seconds: Double) -> String {
        switch seconds {
        case 0: return "Off"
        case 1: return "1 second"
        default: return "\(seconds.formatted()) seconds"
        }
    }

    func refresh() async {
        let core = core
        let result = await Background.result { () -> (RouterState, Settings) in
            let router = core.router { _ in }
            let profiles = try core.profiles { _ in }.list().filter(\.isComplete).map(\.name)
            return (try router.state(comparedWith: core.shipped.linkRouter),
                    LinksModel.settings(stored: router.settings, profiles: profiles))
        }
        switch result {
        case .success(let found): (state, settings) = found
        case .failure(let error): activity.problem = PlainText.sentence(error)
        }
    }

    func setInstalled(_ shouldBeInstalled: Bool) async {
        guard shouldBeInstalled != isInstalled else { return }
        if shouldBeInstalled {
            await install()
        } else if state?.defaultBrowser == .unknown {
            isAskingWhetherAnotherBrowserIsTheDefault = true
        } else {
            await remove(userSaysAnotherBrowserIsTheDefault: false)
        }
    }

    func removeAfterTheUserSaidAnotherBrowserIsTheDefault() async {
        await remove(userSaysAnotherBrowserIsTheDefault: true)
    }

    func makeDefaultBrowser() async {
        let core = core
        _ = await activity.run { messages, _ in try core.router(messages).askToBeTheDefaultBrowser() }
        await refresh()
    }

    func setSwitcherSeconds(_ seconds: Double) async {
        await store { try $0.setSwitcherSeconds(seconds) }
    }

    func moveProfiles(from offsets: IndexSet, to destination: Int) async {
        var order = settings.order
        let moved = offsets.map { order[$0] }
        let before = offsets.filter { $0 < destination }.count
        order.remove(atOffsets: offsets)
        order.insert(contentsOf: moved, at: destination - before)
        await store { try $0.setProfileOrder(order) }
    }

    func setDefaultProfile(_ profile: ProfileName?) async {
        await store { try $0.setDefaultProfile(profile) }
    }

    static func settings(stored: RouterSettings, profiles: [ProfileName]) -> Settings {
        let first = stored.profileOrder.filter(profiles.contains)
        return Settings(switcherSeconds: stored.switcherSeconds,
                        order: first + profiles.filter { !first.contains($0) },
                        defaultProfile: stored.defaultProfile)
    }

    private func install() async {
        let core = core
        let done = await activity.run { messages, _ in try core.router(messages).turnOn(installing: core.shipped.linkRouter) }
        if let done {
            notice = LinksModel.stepsAfterInstalling
                + (done.isRegistered ? "" : " macOS could not register the router. Open it once from Finder.")
        }
        await refresh()
    }

    private func remove(userSaysAnotherBrowserIsTheDefault hasTheWord: Bool) async {
        let core = core
        let done = await activity.run { messages, _ in
            try core.router(messages).turnOff(userSaysAnotherBrowserIsTheDefault: hasTheWord)
        }
        if done != nil { notice = "The link router is removed. Its settings and the click log are kept." }
        await refresh()
    }

    private func store(_ change: @escaping (RouterSettings) throws -> Void) async {
        let core = core
        _ = await activity.run { messages, _ in try change(core.router(messages).settings) }
        await refresh()
    }
}
