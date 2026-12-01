import SplitterCore
import SwiftUI

@MainActor
final class LinksModel: ObservableObject {
    struct Settings: Equatable {
        var switcherSeconds = RouterSettings.usualSwitcherSeconds
        var order: [ProfileName] = []
        var defaultProfile: ProfileName?
        var ruleProfiles: [ProfileName] = []
        var rules: [SiteRule] = []
        var rulesProblem: String?

        func label(of profile: ProfileName) -> String {
            ruleProfiles.contains(profile) ? profile.text : "\(profile.text) (missing)"
        }
    }

    static let stepsAfterInstalling = "The link router is installed. Click \"Make Default…\" and confirm the question "
        + "macOS asks. At the first link, macOS asks once if the router may control Brave Browser. Allow it."

    @Published private(set) var state: RouterState?
    @Published private(set) var settings = Settings()
    @Published var selectedInOrder: String?
    @Published var selectedRule: Int?
    @Published var ruleEdit: RuleEditModel?
    @Published var isAskingWhetherAnotherBrowserIsTheDefault = false
    @Published var notice: String?

    let activity: Activity
    private let services: Services
    private let longWork: LongWork

    init(services: Services, longWork: LongWork) {
        self.services = services
        self.longWork = longWork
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
                    LinksModel.settings(stored: router.settings, profiles: profiles,
                                        ruleProfiles: router.places.installedProfiles))
        }
        if let found {
            if found.1.rules != settings.rules { selectedRule = nil }
            (state, settings) = found
        }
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

    func startAddingRule() {
        ruleEdit = RuleEditModel(position: nil, settings: settings, services: services, longWork: longWork)
    }

    func startEditingRule(at position: Int?) {
        guard let position, settings.rules.indices.contains(position) else { return }
        ruleEdit = RuleEditModel(position: position, settings: settings, services: services, longWork: longWork)
    }

    func removeRule(at position: Int?) async {
        guard let position, settings.rules.indices.contains(position) else { return }
        var rules = settings.rules
        rules.remove(at: position)
        await store(rules, selecting: nil)
    }

    func moveRules(from offsets: IndexSet, to destination: Int) async {
        guard let first = offsets.first else { return }
        var rules = settings.rules
        rules.move(fromOffsets: offsets, toOffset: destination)
        await store(rules, selecting: destination > first ? destination - 1 : destination)
    }

    func canMoveRule(at position: Int?, by step: Int) -> Bool {
        guard let position, settings.rules.indices.contains(position) else { return false }
        return settings.rules.indices.contains(position + step)
    }

    func moveRule(at position: Int?, by step: Int) async {
        guard let position, canMoveRule(at: position, by: step) else { return }
        await moveRules(from: IndexSet(integer: position), to: step > 0 ? position + step + 1 : position + step)
    }

    func importRules(from chosen: Result<URL, Error>) async {
        switch chosen {
        case .success(let file): await importRules(from: file)
        case .failure(let error): activity.refuse(error.localizedDescription)
        }
    }

    func exportRules(to file: URL) async {
        let (services, shown) = (services, settings.rules)
        notice = nil
        let isExported = await activity.run("Exporting the rules") { messages, _ in
            try services.router(messages).settings.exportRules(shown, toCSV: file)
            return true
        } ?? false
        if isExported {
            notice = PlainText.counted(shown.count, "rule was", "rules were")
                + " exported to \(PlainText.path(file))."
        }
        await refresh()
    }

    static func settings(stored: RouterSettings, profiles: [ProfileName],
                         ruleProfiles: [ProfileName]) -> Settings {
        Settings(switcherSeconds: stored.switcherSeconds, order: ordered(profiles, by: stored.profileOrder),
                 defaultProfile: stored.defaultProfile, ruleProfiles: ordered(ruleProfiles, by: stored.profileOrder),
                 rules: stored.rules, rulesProblem: stored.rulesProblem.map { PlainText.sentence($0) })
    }

    private static func ordered(_ profiles: [ProfileName], by order: [ProfileName]) -> [ProfileName] {
        let first = order.filter(profiles.contains)
        return first + profiles.filter { !first.contains($0) }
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

    private func importRules(from file: URL) async {
        let (services, shown) = (services, settings.rules)
        notice = nil
        let outcome = await activity.run("Importing the rules") { messages, _ in
            try services.router(messages).settings.addRules(fromCSV: file, to: shown)
        }
        if let outcome { notice = LinksModel.text(of: outcome) }
        await refresh()
    }

    private static func text(of outcome: RulesAdded) -> String {
        let added = outcome.added == 0 ? "No rules were added."
            : PlainText.counted(outcome.added, "rule was", "rules were") + " added at the end of the list."
        guard outcome.alreadyThere > 0 else { return added }
        return added + " " + PlainText.counted(outcome.alreadyThere, "rule was", "rules were") + " already in the list."
    }

    private func store(_ rules: [SiteRule], selecting position: Int?) async {
        let shown = settings.rules
        let isStored = await store { try $0.setRules(rules, replacing: shown) }
        if isStored { selectedRule = position }
    }

    @discardableResult
    private func store(_ change: @escaping (RouterSettings) throws -> Void) async -> Bool {
        let services = services
        let isStored = await activity.run("Storing the link settings") { messages, _ in
            try change(services.router(messages).settings)
            return true
        } ?? false
        await refresh()
        return isStored
    }
}
