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

        func choices(for row: RuleRow) -> [RuleProfileChoice] {
            let missing = row.profiles.filter { !ruleProfiles.contains($0) }
            return ruleProfiles.map { RuleProfileChoice(profile: $0, isInstalled: true, row: row) }
                + missing.map { RuleProfileChoice(profile: $0, isInstalled: false, row: row) }
        }
    }

    static let storing = "Storing the link settings"
    static let stepsAfterInstalling = "The link router is installed. Click \"Make Default…\" and confirm the question "
        + "macOS asks. At the first link, macOS asks once if the router may control Brave Browser. Allow it."

    @Published private(set) var state: RouterState?
    @Published private(set) var settings = Settings()
    @Published private(set) var rows = RuleRows()
    @Published var selectedInOrder: String?
    @Published var isAskingWhetherAnotherBrowserIsTheDefault = false
    @Published var notice: String?

    let activity: Activity
    private let services: Services
    private let longWork: LongWork
    private var lastInTurn: Task<Void, Never>?

    init(services: Services, longWork: LongWork) {
        self.services = services
        self.longWork = longWork
        activity = Activity(longWork: longWork)
    }

    var isInstalled: Bool { state?.isInstalled ?? false }
    var isDefaultBrowser: Bool { state?.defaultBrowser == .router }

    var canChangeRules: Bool {
        isInstalled && settings.rulesProblem == nil && [nil, LinksModel.storing].contains(longWork.running)
    }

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
        await inTurn { await self.read() }.value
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

    func type(_ site: String, in id: RuleRow.ID) {
        rows.change(id) { $0.type(site) }
    }

    func restoreSite(in id: RuleRow.ID) {
        rows.change(id) { $0.restore() }
    }

    func markUnsavedSite(in id: RuleRow.ID) {
        guard rows[id]?.typedSite != nil else { return }
        rows.change(id) { $0.markUnsaved() }
    }

    @discardableResult
    func saveSite(in id: RuleRow.ID) -> Task<Void, Never>? {
        guard rows[id]?.typedSite != nil else { return nil }
        return save(id, toggling: nil)
    }

    @discardableResult
    func toggle(_ profile: ProfileName, in id: RuleRow.ID) -> Task<Void, Never> {
        save(id, toggling: profile)
    }

    @discardableResult
    func removeRule(_ id: RuleRow.ID, undoManager: UndoManager? = nil) -> Task<Void, Never> {
        inTurn {
            guard let position = self.rows.index(of: id) else { return }
            var removed = self.rows.all[position]
            removed.markUnsaved()
            guard await self.storeRules({ $0.remove(id) }), removed.isStored else { return }
            self.registerUndo(of: removed, at: position, with: undoManager)
        }
    }

    @discardableResult
    func moveRules(from offsets: IndexSet, to destination: Int) -> Task<Void, Never>? {
        let shown = rows.all
        guard let first = offsets.first, shown.indices.contains(first) else { return nil }
        let next = shown.indices.contains(destination) ? shown[destination].id : nil
        return inTurn { await self.storeRules { $0.move(shown[first].id, before: next) } }
    }

    func canMoveRule(_ id: RuleRow.ID, by step: Int) -> Bool {
        canChangeRules && rows.canMove(id, by: step)
    }

    @discardableResult
    func moveRule(_ id: RuleRow.ID, by step: Int) -> Task<Void, Never>? {
        guard canChangeRules else { return nil }
        return inTurn { await self.storeRules { $0.move(id, by: step) } }
    }

    func importRules(from chosen: Result<URL, Error>) async {
        switch chosen {
        case .success(let file): await inTurn { await self.add(from: file) }.value
        case .failure(let error): activity.refuse(error.localizedDescription)
        }
    }

    func exportRules(to file: URL) async {
        await inTurn { await self.export(to: file) }.value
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

    private func add(from file: URL) async {
        let (services, shown) = (services, settings.rules)
        notice = nil
        let outcome = await activity.run("Importing the rules") { messages, _ in
            try services.router(messages).settings.addRules(fromCSV: file, to: shown)
        }
        if let outcome { notice = LinksModel.text(of: outcome) }
        await read()
    }

    private func export(to file: URL) async {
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
        await read()
    }

    private static func text(of outcome: RulesAdded) -> String {
        let added = outcome.added == 0 ? "No rules were added."
            : PlainText.counted(outcome.added, "rule was", "rules were") + " added at the end of the list."
        guard outcome.alreadyThere > 0 else { return added }
        return added + " " + PlainText.counted(outcome.alreadyThere, "rule was", "rules were") + " already in the list."
    }

    private func save(_ id: RuleRow.ID, toggling profile: ProfileName?) -> Task<Void, Never> {
        let typed = rows[id]?.typedSite
        return inTurn {
            let isStored = await self.storeRules { rows in
                rows.change(id) { $0.save(typed: typed, toggling: profile) }
            }
            if !isStored { self.markUnsavedSite(in: id) }
        }
    }

    private func registerUndo(of removed: RuleRow, at position: Int, with undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.putBack(removed, at: position) }
        }
        undoManager?.setActionName("Remove Rule")
    }

    private func putBack(_ row: RuleRow, at position: Int) {
        guard canChangeRules else { return }
        inTurn { await self.storeRules { $0.putBack(row, at: position) } }
    }

    @discardableResult
    private func storeRules(_ change: (inout RuleRows) -> Void) async -> Bool {
        var changed = rows
        change(&changed)
        let (services, rules, shown) = (services, changed.rules, settings.rules)
        guard rules != shown else {
            rows = changed
            return true
        }
        let stored = await activity.run(LinksModel.storing) { messages, _ in
            let settings = services.router(messages).settings
            try settings.setRules(rules, replacing: shown)
            return settings.rules
        }
        guard let stored else {
            await read()
            return false
        }
        change(&rows)
        settings.rules = stored
        rows.show(stored)
        return true
    }

    private func store(_ change: @escaping (RouterSettings) throws -> Void) async {
        let services = services
        await inTurn {
            _ = await self.activity.run(LinksModel.storing) { messages, _ in
                try change(services.router(messages).settings)
                return true
            }
            await self.read()
        }.value
    }

    private func read() async {
        let services = services
        let found = await activity.read { () -> (RouterState, Settings) in
            let router = services.router { _ in }
            let profiles = try services.profiles { _ in }.list().filter(\.isComplete).map(\.name)
            return (try router.state(comparedWith: services.shipped.linkRouter),
                    LinksModel.settings(stored: router.settings, profiles: profiles,
                                        ruleProfiles: router.places.installedProfiles))
        }
        if let found {
            (state, settings) = found
            rows.show(settings.rules)
        }
        if isDefaultBrowser, notice?.hasPrefix(LinksModel.stepsAfterInstalling) == true { notice = nil }
    }

    @discardableResult
    private func inTurn(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let earlier = lastInTurn
        let task = Task {
            await earlier?.value
            await work()
        }
        lastInTurn = task
        return task
    }
}
