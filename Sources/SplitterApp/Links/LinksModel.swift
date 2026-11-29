import SplitterCore
import SwiftUI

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
    @Published var selectedInOrder: String?
    @Published var isAskingWhetherAnotherBrowserIsTheDefault = false
    @Published var notice: String?

    let activity: Activity
    private let services: Services

    init(services: Services, longWork: LongWork) {
        self.services = services
        activity = Activity(longWork: longWork)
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

    var defaultProfileChoices: [String] {
        let known = settings.order.map(\.text)
        let stored = [settings.defaultProfile?.text].compactMap { $0 }
        return known + stored.filter { !known.contains($0) }
    }

    static func switcherText(for seconds: Double) -> String {
        switch seconds {
        case 0: return "Off"
        case 1: return "1 second"
        default: return "\(seconds.formatted()) seconds"
        }
    }

    func refresh() async {
        let services = services
        let found = await activity.read { () -> (RouterState, Settings) in
            let router = services.router { _ in }
            let profiles = try services.profiles { _ in }.list().filter(\.isComplete).map(\.name)
            return (try router.state(comparedWith: services.shipped.linkRouter),
                    LinksModel.settings(stored: router.settings, profiles: profiles))
        }
        if let found { (state, settings) = found }
        if isDefaultBrowser, notice?.hasPrefix(LinksModel.stepsAfterInstalling) == true { notice = nil }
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
        let services = services
        notice = nil
        _ = await activity.run("Asking macOS for the default browser") { messages, _ in
            try services.router(messages).askToBeTheDefaultBrowser()
        }
        await refresh()
    }

    func setSwitcherSeconds(_ seconds: Double) async {
        await store { try $0.setSwitcherSeconds(seconds) }
    }

    func moveProfiles(from offsets: IndexSet, to destination: Int) async {
        var order = settings.order
        order.move(fromOffsets: offsets, toOffset: destination)
        await store { try $0.setProfileOrder(order) }
    }

    func canMove(_ name: String?, by step: Int) -> Bool {
        guard let index = settings.order.firstIndex(where: { $0.text == name }) else { return false }
        return settings.order.indices.contains(index + step)
    }

    func move(_ name: String?, by step: Int) async {
        guard canMove(name, by: step), let index = settings.order.firstIndex(where: { $0.text == name }) else { return }
        await moveProfiles(from: IndexSet(integer: index), to: step > 0 ? index + step + 1 : index + step)
    }

    func setDefaultProfile(named name: String?) async {
        let profile = name.flatMap { ProfileName($0) }
        await store { try $0.setDefaultProfile(profile) }
    }

    static func settings(stored: RouterSettings, profiles: [ProfileName]) -> Settings {
        let first = stored.profileOrder.filter(profiles.contains)
        return Settings(switcherSeconds: stored.switcherSeconds,
                        order: first + profiles.filter { !first.contains($0) },
                        defaultProfile: stored.defaultProfile)
    }

    private func install() async {
        let services = services
        notice = nil
        let done = await activity.run("Installing the link router") { messages, _ in
            try services.router(messages).turnOn(installing: services.shipped.linkRouter)
        }
        if let done {
            notice = LinksModel.stepsAfterInstalling
                + (done.isRegistered ? "" : " macOS could not register the router. Open it once from Finder.")
        }
        await refresh()
    }

    private func remove(userSaysAnotherBrowserIsTheDefault hasTheWord: Bool) async {
        let services = services
        notice = nil
        let done = await activity.run("Removing the link router") { messages, _ in
            try services.router(messages).turnOff(userSaysAnotherBrowserIsTheDefault: hasTheWord)
        }
        if done != nil { notice = "The link router is removed. Its settings and the click log are kept." }
        await refresh()
    }

    private func store(_ change: @escaping (RouterSettings) throws -> Void) async {
        let services = services
        _ = await activity.run("Storing the link settings") { messages, _ in
            try change(services.router(messages).settings)
            return true
        }
        await refresh()
    }
}
