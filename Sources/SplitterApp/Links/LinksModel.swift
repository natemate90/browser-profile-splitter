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
    }

    private struct RulesVersion {
        var number = 0
        var reason = ""
    }

    private struct RemovedRule {
        let row: RuleRow
        let position: Int
    }

    static let storing = "Storing the link settings"
    static let rulesChangedOutside = "The rules were changed outside the app, so one or more of your changes were not "
        + "made. Look at the list again, then try again."
    static let routerIsMissing = "The link router is not installed. Install it first, then try again."
    static let stepsAfterInstalling = "The link router is installed. Click \"Make Default…\" and confirm the question "
        + "macOS asks. At the first link, macOS asks once if the router may control Brave Browser. Allow it."

    @Published private(set) var state: RouterState?
    @Published private(set) var settings = Settings()
    @Published private(set) var rows = RuleRows()
    @Published private var waitingEdits = 0
    @Published var selectedInOrder: String?
    @Published var isAskingWhetherAnotherBrowserIsTheDefault = false
    @Published var notice: String?

    let activity: Activity
    let rulesActivity: Activity
    private let services: Services
    private let longWork: LongWork
    private var lastInTurn: Task<Void, Never>?
    private var rulesVersion = RulesVersion()
    private var removedRules: [RemovedRule] = []

    init(services: Services, longWork: LongWork) {
        self.services = services
        self.longWork = longWork
        activity = Activity(longWork: longWork)
        rulesActivity = Activity(longWork: longWork)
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

    func choices(for row: RuleRow) -> [RuleProfileChoice] {
        let missing = row.profiles.filter { !settings.ruleProfiles.contains($0) }
        return (settings.ruleProfiles + missing).map { profile in
            RuleProfileChoice(profile: profile, isInstalled: !missing.contains(profile),
                              canChange: waitingEdits > 0 || row.canToggle(profile), row: row)
        }
    }

    @discardableResult
    func restoreSite(in id: RuleRow.ID) -> Task<Void, Never> {
        rows.change(id) { $0.restore() }
        return inTurn { self.rows.change(id) { $0.clearChoices() } }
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
        edit(id) { [weak undoManager] in
            guard let position = self.rows.index(of: id) else { return true }
            var row = self.rows.all[position]
            row.markUnsaved()
            guard await self.storeRules({ $0.remove(id) }) else { return false }
            if row.isStored {
                self.removedRules.append(RemovedRule(row: row, position: position))
                self.registerUndo(with: undoManager)
            }
            return true
        }
    }

    @discardableResult
    func moveRules(from offsets: IndexSet, to destination: Int) -> Task<Void, Never>? {
        let shown = rows.all
        guard let first = offsets.first, shown.indices.contains(first) else { return nil }
        let id = shown[first].id
        let next = shown.indices.contains(destination) ? shown[destination].id : nil
        return edit(id) { await self.storeRules { $0.move(id, before: next) } }
    }

    func canMoveUp(_ row: RuleRow) -> Bool {
        canChangeRules && rows.canMoveUp(row)
    }

    func canMoveDown(_ row: RuleRow) -> Bool {
        canChangeRules && rows.canMoveDown(row)
    }

    @discardableResult
    func moveRule(_ id: RuleRow.ID, by step: Int) -> Task<Void, Never>? {
        guard canChangeRules else { return nil }
        return edit(id) { await self.storeRules { $0.move(id, by: step) } }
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
        let done = await activity.run("Importing the rules") { messages, _ in
            let settings = services.router(messages).settings
            return (outcome: try settings.addRules(fromCSV: file, to: shown), stored: settings.rules)
        }
        if let done {
            notice = LinksModel.text(of: done.outcome)
            show(done.stored, expecting: shown + done.stored.suffix(done.outcome.added))
        }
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
        return edit(id) {
            if let profile { self.rows.change(id) { $0.choose(profile) } }
            return await self.storeRules { rows in
                rows.change(id) { $0.save(typed: typed, toggling: profile) }
            }
        }
    }

    private func registerUndo(with undoManager: UndoManager?) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: undoManager) { [weak self] undoManager in
            MainActor.assumeIsolated { self?.putBackTheLastRemovedRule(with: undoManager) }
        }
        undoManager.setActionName("Remove Rule")
    }

    private func putBackTheLastRemovedRule(with undoManager: UndoManager) {
        let tryAgainLater = { [weak undoManager] in self.registerUndo(with: undoManager) }
        edit(ifNotMade: tryAgainLater) {
            guard let removed = self.removedRules.last else { return true }
            guard self.isInstalled else {
                self.rulesActivity.refuse(LinksModel.routerIsMissing)
                return false
            }
            guard await self.storeRules({ $0.putBack(removed.row, at: removed.position) }) else { return false }
            self.removedRules.removeLast()
            return true
        }
    }

    @discardableResult
    private func edit(_ id: RuleRow.ID? = nil, ifNotMade: @escaping @MainActor () -> Void = {},
                      _ work: @escaping @MainActor () async -> Bool) -> Task<Void, Never> {
        let version = rulesVersion.number
        waitingEdits += 1
        return inTurn {
            if await !self.make(work, for: version) {
                if let id { self.markUnsavedSite(in: id) }
                ifNotMade()
            }
            self.waitingEdits -= 1
        }
    }

    private func make(_ work: @MainActor () async -> Bool, for version: Int) async -> Bool {
        guard version == rulesVersion.number else {
            rulesActivity.refuse(rulesVersion.reason)
            return false
        }
        return await work()
    }

    private func startNewVersion(because reason: String) {
        rulesVersion = RulesVersion(number: rulesVersion.number + 1, reason: reason)
    }

    private func show(_ stored: [SiteRule], expecting expected: [SiteRule]) {
        if stored != expected { startNewVersion(because: LinksModel.rulesChangedOutside) }
        settings.rules = stored
        rows.show(stored)
    }

    private func storeRules(_ change: (inout RuleRows) -> Void) async -> Bool {
        var changed = rows
        change(&changed)
        let (services, rules, shown) = (services, changed.rules, settings.rules)
        guard rules != shown else {
            rows = changed
            return true
        }
        let stored = await rulesActivity.run(LinksModel.storing) { messages, _ in
            let settings = services.router(messages).settings
            try settings.setRules(rules, replacing: shown)
            return settings.rules
        }
        guard let stored else {
            let reason = rulesActivity.problem ?? LinksModel.rulesChangedOutside
            await read()
            startNewVersion(because: reason)
            return false
        }
        change(&rows)
        show(stored, expecting: rules)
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
            let profiles = try services.profiles { _ in }.list().filter { $0.isComplete && $0.browser == .brave }.map(\.name)
            return (try router.state(comparedWith: services.shipped.linkRouter),
                    LinksModel.settings(stored: router.settings, profiles: profiles,
                                        ruleProfiles: router.places.installedProfiles))
        }
        if let found {
            let expected = settings.rules
            (state, settings) = found
            show(settings.rules, expecting: expected)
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
