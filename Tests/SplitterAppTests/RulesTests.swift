import Combine
import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct RulesTests {
    let app: AppScene
    let model: LinksModel

    init() throws {
        app = try AppScene()
        model = LinksModel(services: app.services, longWork: app.longWork)
        try app.scene.makeProfileAsTheBashInstallerDid("Work")
        try app.scene.makeProfileAsTheBashInstallerDid("Personal")
    }

    private var stored: RouterSettings { RouterSettings(folder: app.locations.router) }
    private var file: URL { app.locations.router.appendingPathComponent("rules") }

    private func rule(_ site: String, _ names: String...) throws -> SiteRule {
        try SiteRule(site: SitePattern(site), profiles: names.map { try app.scene.name($0) })
    }

    private func storeThreeRules() async throws -> [SiteRule] {
        let rules = [try rule("a.example", "Work"), try rule("b.example", "Personal"),
                     try rule("c.example", "Work", "Personal")]
        try stored.setRules(rules, replacing: [])
        await model.refresh()
        #expect(model.settings.rules == rules && model.settings.rulesProblem == nil)
        return rules
    }

    private func id(_ index: Int) -> RuleRow.ID { model.rows.all[index].id }

    private func choices(_ index: Int) -> [RuleProfileChoice] {
        model.choices(for: model.rows.all[index])
    }

    private func storedRules(during work: () async -> Void) async -> [[SiteRule]] {
        var shown: [[SiteRule]] = []
        let subscription = model.$settings.map(\.rules).removeDuplicates().sink { shown.append($0) }
        await work()
        subscription.cancel()
        return shown
    }

    @Test func aNewRuleIsStoredByTypingASiteAndClickingAProfile() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let new = id(3)
        model.type("https://GitHub.com/acme-org/", in: new)
        #expect(stored.rules == rules)
        await model.toggle(app.work, in: new).value
        #expect(stored.rules == rules + [try rule("github.com/acme-org", "Work")])
        #expect(model.rows.all.count == 5 && id(3) == new && model.rows.all[3].site == "github.com/acme-org")
        #expect(model.rows.all[4].isEmpty && model.rows.all[4].problem == nil)
    }

    @Test func aProfileClickedBeforeTheSiteIsKeptUntilTheSiteIsSaved() async throws {
        defer { app.remove() }
        await model.refresh()
        let (new, personal) = (id(0), try app.scene.name("Personal"))
        await model.toggle(app.work, in: new).value
        await model.toggle(personal, in: new).value
        #expect(model.rows.all[0].profiles == [app.work, personal] && model.rows.all[0].problem == nil)
        model.type("*.example", in: new)
        await model.toggle(app.work, in: new).value
        #expect(model.rows.all[0].profiles == [personal] && model.rows.all[0].typedSite == "*.example")
        #expect(model.rows.all[0].problem?.hasPrefix("A site cannot hold wildcards.") == true)
        #expect(!app.scene.exists(file))
        model.type("a.example", in: new)
        #expect(model.rows.all[0].problem == nil && !app.scene.exists(file))
        await model.saveSite(in: new)?.value
        #expect(stored.rules == [try rule("a.example", "Personal")] && model.rows.all.count == 2)
    }

    @Test func aNewSiteWithoutAProfileIsNotStoredAndEscapeClearsTheRow() async throws {
        defer { app.remove() }
        await model.refresh()
        model.type("a.example", in: id(0))
        await model.saveSite(in: id(0))?.value
        #expect(model.rows.all[0].problem == "A rule needs at least one profile." && !app.scene.exists(file))
        await model.restoreSite(in: id(0)).value
        #expect(model.rows.all.count == 1 && model.rows.all[0].isEmpty && model.rows.all[0].problem == nil)
        #expect(model.saveSite(in: id(0)) == nil)
    }

    @Test func quickClicksInTheNewRowAllCountForTheSameRule() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let new = id(3)
        model.type("d.example", in: new)
        model.toggle(app.work, in: new)
        model.toggle(try app.scene.name("Personal"), in: new)
        await model.saveSite(in: new)?.value
        #expect(stored.rules == rules + [try rule("d.example", "Work", "Personal")])
        #expect(model.rulesActivity.problem == nil && model.rows.all.count == 5 && model.rows.all[4].isEmpty)
    }

    @Test func aClickDuringARefreshWithoutOutsideChangesCounts() async throws {
        defer { app.remove() }
        let rules = [try rule("a.example", "Work")]
        try stored.setRules(rules, replacing: [])
        let held = HeldCall(afterCalls: 1)
        app.beforeProfiles = held.waitIfFirst
        let model = LinksModel(services: app.services, longWork: app.longWork)
        await model.refresh()
        let refresh = Task { await model.refresh() }
        await held.isHeld.wait()
        let new = model.rows.all[1].id
        model.type("b.example", in: new)
        let click = model.toggle(app.work, in: new)
        held.release()
        await refresh.value
        await click.value
        #expect(stored.rules == rules + [try rule("b.example", "Work")])
        #expect(model.rulesActivity.problem == nil && model.rows[new]?.isStored == true)
    }

    @Test func aClickOnARuleThatARefreshFindsGoneIsNotMadeAndSaysWhy() async throws {
        defer { app.remove() }
        let rules = [try rule("a.example", "Work"), try rule("b.example", "Work", "Personal")]
        try stored.setRules(rules, replacing: [])
        let held = HeldCall(afterCalls: 1)
        app.beforeProfiles = held.waitIfFirst
        let model = LinksModel(services: app.services, longWork: app.longWork)
        await model.refresh()
        let gone = model.rows.all[1].id
        model.type("typed.example", in: gone)
        try stored.setRules([rules[0]], replacing: rules)
        let refresh = Task { await model.refresh() }
        await held.isHeld.wait()
        let click = model.toggle(app.work, in: gone)
        held.release()
        await refresh.value
        await click.value
        #expect(stored.rules == [rules[0]] && model.rulesActivity.problem == LinksModel.rulesChangedOutside)
        #expect(model.rows[gone]?.typedSite == "typed.example" && model.rows[gone]?.profiles == [])
        #expect(model.rows[gone]?.problem == RuleRow.ruleIsGone)
    }

    @Test func aClickOnARuleThatAFailedWriteFindsGoneStoresNoNewRule() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let gone = id(2)
        model.type("typed.example", in: gone)
        try stored.setRules([rules[0], rules[1]], replacing: rules)
        model.toggle(try app.scene.name("Personal"), in: id(0))
        await model.toggle(app.work, in: gone).value
        #expect(stored.rules == [rules[0], rules[1]] && model.rows[gone]?.profiles == [])
        #expect(model.rows[gone]?.typedSite == "typed.example" && model.rows[gone]?.problem == RuleRow.ruleIsGone)
    }

    @Test func afterAFailedWriteEarlierClicksAreNotMadeAndTheProblemStays() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let changed = rules + [try rule("d.example", "Work")]
        try stored.setRules(changed, replacing: rules)
        model.toggle(try app.scene.name("Personal"), in: id(0))
        await model.toggle(app.work, in: id(1)).value
        await model.setSwitcherSeconds(2)
        #expect(stored.rules == changed && model.settings.rules == changed)
        #expect(model.rulesActivity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        await model.toggle(app.work, in: id(1)).value
        #expect(stored.rules == [rules[0], try rule("b.example", "Personal", "Work"), rules[2], changed[3]])
        #expect(model.rulesActivity.problem == nil)
    }

    @Test func aNewRuleThatWasNotStoredKeepsItsProfileForReturn() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let new = id(3)
        model.type("d.example", in: new)
        await model.saveSite(in: new)?.value
        #expect(model.rows[new]?.problem == "A rule needs at least one profile.")
        try stored.setRules([rules[0]], replacing: rules)
        await model.toggle(app.work, in: new).value
        #expect(stored.rules == [rules[0]] && model.rows[new]?.problem == RuleRow.notSaved)
        #expect(model.rows[new]?.typedSite == "d.example" && model.rows[new]?.profiles == [app.work])
        await model.saveSite(in: new)?.value
        #expect(stored.rules == [rules[0], try rule("d.example", "Work")])
        #expect(model.rulesActivity.problem == nil && model.rows[new]?.problem == nil)
    }

    @Test func escapeClearsTheNewRowAlsoRightAfterAClick() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let new = id(3)
        model.type("d.example", in: new)
        #expect(app.longWork.begin("Updating Brave"))
        await model.toggle(app.work, in: new).value
        app.longWork.end()
        model.toggle(app.work, in: new)
        await model.restoreSite(in: new).value
        #expect(stored.rules == rules && model.rows[new]?.isEmpty == true && model.rows[new]?.problem == nil)
    }

    @Test func aClickDuringAnImportCountsAfterIt() async throws {
        defer { app.remove() }
        let rules = [try rule("a.example", "Work")]
        try stored.setRules(rules, replacing: [])
        let csv = app.scene.outside.appendingPathComponent("import.csv")
        try app.scene.write("b.example,Work\n", to: csv)
        let held = HeldCall(afterCalls: 1)
        app.beforeRouter = held.waitIfFirst
        let model = LinksModel(services: app.services, longWork: app.longWork)
        await model.refresh()
        let load = Task { await model.importRules(from: .success(csv)) }
        await held.isHeld.wait()
        let click = model.toggle(try app.scene.name("Personal"), in: model.rows.all[0].id)
        held.release()
        await load.value
        await click.value
        #expect(stored.rules == [try rule("a.example", "Work", "Personal"), try rule("b.example", "Work")])
        #expect(model.rulesActivity.problem == nil && model.activity.problem == nil)
    }

    @Test func aTypedSiteIsStoredOnlyWhenItIsSavedAndChangesOnlyThatRule() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let edited = id(2)
        model.type("d.exa", in: edited)
        model.type("d.example", in: edited)
        await model.refresh()
        #expect(stored.rules == rules && model.rows[edited]?.site == "d.example")
        await model.saveSite(in: edited)?.value
        #expect(stored.rules == [rules[0], rules[1], try rule("d.example", "Work", "Personal")])
        #expect(id(2) == edited && model.rows[edited]?.typedSite == nil)
    }

    @Test func aClickStoresTheTypedSiteAndTheProfileInOneWrite() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let changed = [try rule("d.example", "Work", "Personal"), rules[1], rules[2]]
        let personal = try app.scene.name("Personal")
        model.type("d.example", in: id(0))
        let shown = await storedRules {
            let click = model.toggle(personal, in: id(0))
            let focusLoss = model.saveSite(in: id(0))
            await click.value
            await focusLoss?.value
        }
        #expect(shown == [rules, changed] && stored.rules == changed && model.rulesActivity.problem == nil)
    }

    @Test func textTypedWhileTheSiteIsBeingStoredIsKeptAndNotStored() async throws {
        defer { app.remove() }
        let held = HeldCall()
        app.beforeRouter = held.waitIfFirst
        let model = LinksModel(services: app.services, longWork: app.longWork)
        let new = model.rows.all[0].id
        model.type("d.example", in: new)
        let click = model.toggle(app.work, in: new)
        await held.isHeld.wait()
        #expect(app.longWork.running == LinksModel.storing)
        model.type("d.example/team", in: new)
        held.release()
        await click.value
        #expect(stored.rules == [try rule("d.example", "Work")])
        #expect(model.rows[new]?.isStored == true && model.rows[new]?.typedSite == "d.example/team")
    }

    @Test func anInvalidOrEmptySiteIsExplainedAndTheStoredRuleStays() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.type("*.example.com", in: id(0))
        await model.saveSite(in: id(0))?.value
        #expect(model.rows.all[0].problem
            == "A site cannot hold wildcards. Its subdomains are always included.")
        await model.toggle(try app.scene.name("Personal"), in: id(0)).value
        #expect(model.rows.all[0].site == "*.example.com" && stored.rules == rules)
        model.type("", in: id(0))
        await model.saveSite(in: id(0))?.value
        #expect(model.rows.all[0].problem == "Type a site, such as github.com/acme-org.")
        #expect(model.rows.all[0].site.isEmpty && model.rows.all[0].name == "a.example" && stored.rules == rules)
        model.restoreSite(in: id(0))
        #expect(model.rows.all[0].site == "a.example" && model.rows.all[0].problem == nil)
        #expect(model.saveSite(in: id(0)) == nil && stored.rules == rules)
    }

    @Test func theLastProfileOfARuleStaysOnAlsoAfterQuickClicks() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let personal = try app.scene.name("Personal")
        model.toggle(app.work, in: id(2))
        await model.toggle(personal, in: id(2)).value
        #expect(stored.rules == [rules[0], rules[1], try rule("c.example", "Personal")])
        #expect(choices(2).map(\.canChange) == [false, true] && model.rulesActivity.problem == nil)
        #expect(choices(2)[0].help == "Personal. A rule needs at least one profile. Turn on another one first.")
        #expect(choices(3).map(\.canChange) == [true, true])
    }

    @Test func aQuickSwapCanTurnOffWhatWasTheLastProfile() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        var updates = 0
        let subscription = model.objectWillChange.sink { updates += 1 }
        #expect(choices(0).map(\.canChange) == [true, false])
        model.toggle(try app.scene.name("Personal"), in: id(0))
        #expect(choices(0).map(\.canChange) == [true, true] && updates > 0)
        let last = model.toggle(app.work, in: id(0))
        await last.value
        subscription.cancel()
        #expect(stored.rules == [try rule("a.example", "Personal"), rules[1], rules[2]])
        #expect(choices(0).map(\.canChange) == [false, true])
    }

    @Test func profilesKeepTheOrderTheyWereSelectedInAndShowIt() async throws {
        defer { app.remove() }
        _ = try await storeThreeRules()
        let personal = try app.scene.name("Personal")
        #expect(choices(2).map(\.selectedSymbol) == ["2.circle.fill", "1.circle.fill"])
        #expect(choices(0).map(\.selectedSymbol) == [nil, "checkmark.circle.fill"])
        #expect(choices(2)[0].spokenName == "Personal, c.example" && choices(2)[0].hint == "Number 2 in this rule.")
        #expect(choices(3)[0].spokenName == "Personal, new rule" && !choices(3)[0].isSelected)
        model.toggle(app.work, in: id(2))
        await model.toggle(app.work, in: id(2)).value
        #expect(model.rows.all[2].profiles == [personal, app.work] && stored.rules == model.settings.rules)
        #expect(choices(2).map(\.selectedSymbol) == ["1.circle.fill", "2.circle.fill"])
    }

    @Test func aProfileWithoutAnIconShowsTwoLettersOfItsName() throws {
        defer { app.remove() }
        let initials = try ["Work", "Client A", "a-b-c", "X"].map { name in
            RuleProfileChoice(profile: try app.scene.name(name), isInstalled: true, canChange: true,
                              row: RuleRow()).initials
        }
        #expect(initials == ["Wo", "CA", "ab", "X"])
    }

    @Test func aMissingProfileStaysUntilItIsTurnedOff() async throws {
        defer { app.remove() }
        let (first, gone) = (try rule("a.example", "Work"), try app.scene.name("Gone"))
        try stored.setRules([first, try rule("b.example", "Gone", "Work")], replacing: [])
        await model.refresh()
        #expect(choices(0).map(\.title) == ["Personal", "Work"])
        #expect(choices(1).map(\.title) == ["Personal", "Work", "Gone (missing)"])
        model.type("c.example", in: id(1))
        await model.saveSite(in: id(1))?.value
        await model.toggle(try app.scene.name("Personal"), in: id(1)).value
        #expect(stored.rules == [first, try rule("c.example", "Gone", "Work", "Personal")])
        await model.toggle(gone, in: id(1)).value
        #expect(stored.rules == [first, try rule("c.example", "Work", "Personal")])
        #expect(choices(1).map(\.title) == ["Personal", "Work"])
    }

    @Test func aProfileIsMissingForARuleOnlyWhenTheRouterCannotUseIt() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Client A")
        let (personal, clientA) = (try app.scene.name("Personal"), try app.scene.name("Client A"))
        try FileManager.default.removeItem(at: app.locations.launcher(of: app.work))
        await model.refresh()
        #expect(model.settings.order == [clientA, personal] && model.defaultProfileChoices == ["Client A", "Personal"])
        #expect(model.settings.ruleProfiles == [clientA, personal, app.work])
        try FileManager.default.removeItem(at: app.locations.appCopy(of: personal))
        try FileManager.default.removeItem(at: app.locations.data(of: clientA))
        await model.refresh()
        #expect(choices(0).map(\.profile) == [app.work])
        #expect(RouterPlaces(locations: app.locations).installedProfiles == [app.work])
    }

    @Test func aRemovedRuleCanBePutBackInItsPlaceWithWhatWasTyped() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        let rules = try await storeThreeRules()
        let (removed, undoManager) = (id(1), UndoManager())
        model.type("d.example", in: removed)
        await inOneUndo(undoManager) { await model.removeRule(removed, undoManager: undoManager).value }
        #expect(stored.rules == [rules[0], rules[2]] && model.rows[removed] == nil)
        #expect(undoManager.undoActionName == "Remove Rule")
        undoManager.undo()
        await model.refresh()
        #expect(stored.rules == rules && id(1) == removed && model.rows[removed]?.typedSite == "d.example")
        #expect(model.rows[removed]?.problem == RuleRow.notSaved && model.rows.all.count == 4)
    }

    private func inOneUndo(_ undoManager: UndoManager, _ work: () async -> Void) async {
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        await work()
        undoManager.endUndoGrouping()
    }

    private func undoAndWait(_ undoManager: UndoManager) async {
        undoManager.undo()
        await inOneUndo(undoManager) { await model.refresh() }
    }

    @Test func anUndoWithoutTheRouterSaysWhyAndCanBeTriedAgain() async throws {
        defer { app.remove() }
        try app.makeAnotherBrowserTheDefault()
        await model.setInstalled(true)
        let rules = try await storeThreeRules()
        let (removed, undoManager) = (id(1), UndoManager())
        model.type("typed.example", in: removed)
        await inOneUndo(undoManager) { await model.removeRule(removed, undoManager: undoManager).value }
        await model.setInstalled(false)
        #expect(!model.isInstalled)
        await undoAndWait(undoManager)
        #expect(model.rulesActivity.problem == LinksModel.routerIsMissing && stored.rules == [rules[0], rules[2]])
        await model.setInstalled(true)
        await undoAndWait(undoManager)
        #expect(stored.rules == rules && model.rows[removed]?.typedSite == "typed.example")
        #expect(model.rulesActivity.problem == nil)
    }

    @Test func anUndoThatCannotBeStoredSaysWhyAndCanBeTriedAgain() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        let rules = try await storeThreeRules()
        let (undoManager, added) = (UndoManager(), try rule("d.example", "Work"))
        await inOneUndo(undoManager) { await model.removeRule(id(1), undoManager: undoManager).value }
        try stored.setRules([rules[0], rules[2], added], replacing: [rules[0], rules[2]])
        await undoAndWait(undoManager)
        #expect(model.rulesActivity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        #expect(stored.rules == [rules[0], rules[2], added])
        await undoAndWait(undoManager)
        #expect(stored.rules == rules + [added] && model.rulesActivity.problem == nil)
    }

    @Test func twoUndosThatWereRefusedStillPutTheRulesBackInOrder() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        let rules = try await storeThreeRules()
        let undoManager = UndoManager()
        await inOneUndo(undoManager) { await model.removeRule(id(0), undoManager: undoManager).value }
        await inOneUndo(undoManager) { await model.removeRule(id(0), undoManager: undoManager).value }
        #expect(app.longWork.begin("Updating Brave"))
        undoManager.undo()
        await undoAndWait(undoManager)
        #expect(model.rulesActivity.problem == app.longWork.reasonToWait && stored.rules == [rules[2]])
        app.longWork.end()
        await undoAndWait(undoManager)
        #expect(stored.rules == rules)
    }

    @Test func aRuleThatCouldNotBeRemovedStaysAndLeavesNothingToUndo() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let undoManager = UndoManager()
        #expect(app.longWork.begin("Updating Brave"))
        await model.removeRule(id(0), undoManager: undoManager).value
        #expect(stored.rules == rules && model.rows.rules == rules && !undoManager.canUndo)
    }

    @Test func removingTheNewRowOnlyClearsIt() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let (new, undoManager) = (id(3), UndoManager())
        model.type("d.example", in: new)
        await model.removeRule(new, undoManager: undoManager).value
        #expect(stored.rules == rules && model.rows.all.count == 4 && model.rows.all[3].isEmpty && id(3) != new)
        #expect(!undoManager.canUndo)
    }

    @Test func rulesAreReorderedAndTheNewRowStaysLast() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        let rules = try await storeThreeRules()
        let (moved, new) = (id(2), id(3))
        await model.moveRules(from: IndexSet(integer: 2), to: 0)?.value
        #expect(stored.rules == [rules[2], rules[0], rules[1]] && id(0) == moved)
        await model.moveRule(moved, by: 1)?.value
        #expect(stored.rules == [rules[0], rules[2], rules[1]] && id(1) == moved)
        await model.moveRules(from: IndexSet(integer: 0), to: 4)?.value
        #expect(stored.rules == [rules[2], rules[1], rules[0]] && id(3) == new)
        await model.moveRules(from: IndexSet(integer: 3), to: 0)?.value
        #expect(stored.rules == [rules[2], rules[1], rules[0]] && id(3) == new)
        model.moveRule(id(0), by: 1)
        await model.moveRule(id(0), by: 1)?.value
        #expect(stored.rules == [rules[1], rules[0], rules[2]] && model.rulesActivity.problem == nil)
    }

    @Test func theMoveChoicesFollowAddedAndMovedRules() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        try stored.setRules([try rule("a.example", "Work")], replacing: [])
        await model.refresh()
        let (first, second) = (id(0), id(1))
        #expect(model.rows.all.map(model.canMoveUp) == [false, false])
        #expect(model.rows.all.map(model.canMoveDown) == [false, false])
        model.type("b.example", in: second)
        await model.toggle(app.work, in: second).value
        #expect(model.rows.all.map(model.canMoveUp) == [false, true, false])
        #expect(model.rows.all.map(model.canMoveDown) == [true, false, false])
        await model.moveRule(first, by: 1)?.value
        let moved = try #require(model.rows[first])
        #expect(id(0) == second && model.canMoveUp(moved) && !model.canMoveDown(moved))
        #expect(app.longWork.begin("Updating Brave"))
        #expect(!model.canMoveUp(moved))
    }

    @Test func typedTextStaysWithItsOwnRowWhenIdenticalRulesMoveOrGo() async throws {
        defer { app.remove() }
        await model.setInstalled(true)
        let (twin, other) = (try rule("a.example", "Work"), try rule("b.example", "Work"))
        try stored.setRules([twin, other, twin], replacing: [])
        await model.refresh()
        let (first, second, new) = (id(0), id(2), id(3))
        model.type("typed.example", in: second)
        model.type("new.example", in: new)
        await model.moveRules(from: IndexSet(integer: 2), to: 0)?.value
        #expect(model.rows.all.map(\.typedSite) == ["typed.example", nil, nil, "new.example"])
        try await importRules("c.example,Work\n")
        #expect(model.rows.all.map(\.typedSite) == ["typed.example", nil, nil, nil, "new.example"])
        await model.removeRule(first).value
        await model.refresh()
        #expect(model.rows.all.map(\.typedSite) == ["typed.example", nil, nil, "new.example"])
        #expect(stored.rules == [twin, other, try rule("c.example", "Work")])
        #expect(id(0) == second && id(3) == new)
        await model.exportRules(to: app.scene.outside.appendingPathComponent("export.csv"))
        #expect(model.rows[second]?.typedSite == "typed.example" && model.rows[new]?.typedSite == "new.example")
    }

    @Test func aFileWithALineTheAppCannotReadIsShownAsAProblemAndIsNotChanged() async throws {
        defer { app.remove() }
        let text = "site\ta.example\tWork\nnot a rule\n"
        try app.scene.write(text, to: file)
        await model.refresh()
        #expect(model.settings.rules == [try rule("a.example", "Work")])
        #expect(model.settings.rulesProblem?.hasPrefix("The rules cannot be changed or exported, because some lines in ") == true)
        model.type("b.example", in: id(0))
        await model.saveSite(in: id(0))?.value
        #expect(model.rulesActivity.problem == model.settings.rulesProblem && app.scene.text(of: file) == text)
        #expect(model.rows.all[0].typedSite == "b.example" && model.rows.all[0].problem == RuleRow.notSaved)
    }

    @Test func rulesChangedOutsideTheAppAreShownAndTypedTextIsKept() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        let (gone, kept, new) = (id(0), id(1), id(3))
        model.type("typed.example", in: gone)
        model.type("d.example", in: kept)
        try stored.setRules([rules[1]], replacing: rules)
        await model.saveSite(in: kept)?.value
        #expect(model.rulesActivity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        #expect(stored.rules == [rules[1]] && model.settings.rules == [rules[1]])
        #expect(model.rows.all.map(\.id) == [kept, gone, new])
        #expect(model.rows.all.map(\.typedSite) == ["d.example", "typed.example", nil])
        #expect(model.rows.all.map(\.problem) == [RuleRow.notSaved, RuleRow.ruleIsGone, nil])
        #expect(model.rows[gone]?.profiles == [])
        await model.saveSite(in: kept)?.value
        await model.toggle(app.work, in: gone).value
        #expect(stored.rules == [try rule("d.example", "Personal"), try rule("typed.example", "Work")])
        #expect(model.rows.all.map(\.id) == [kept, gone, new] && model.rows.all[0].problem == nil)
    }

    @Test func aRowThatLeavesTheScreenKeepsItsTypedSiteAndSaysItIsNotSaved() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.type("d.example", in: id(0))
        model.markUnsavedSite(in: id(0))
        model.markUnsavedSite(in: id(1))
        #expect(model.rows.all.map(\.problem) == [RuleRow.notSaved, nil, nil, nil])
        #expect(model.rows.all[0].typedSite == "d.example" && stored.rules == rules)
        model.type("e.example", in: id(3))
        model.markUnsavedSite(in: id(3))
        #expect(model.rows.all[3].problem == "A rule needs at least one profile.")
    }

    private func importRules(_ text: String) async throws {
        let csv = app.scene.outside.appendingPathComponent("import.csv")
        try app.scene.write(text, to: csv)
        await model.importRules(from: .success(csv))
    }

    @Test func importAddsRulesAndSaysHowManyWereAddedAndAlreadyThere() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        try await importRules("d.example,Work\na.example,Work\ne.example,Gone\n")
        #expect(model.settings.rules == rules + [try rule("d.example", "Work"), try rule("e.example", "Gone")])
        #expect(stored.rules == model.settings.rules && model.activity.problem == nil)
        #expect(model.notice == "2 rules were added at the end of the list. 1 rule was already in the list.")
        try await importRules("d.example,Work\n")
        #expect(model.notice == "No rules were added. 1 rule was already in the list.")
        try await importRules("f.example,Work\n")
        #expect(model.notice == "1 rule was added at the end of the list.")
    }

    @Test func anImportWithABadRowShowsTheRowAndChangesNothing() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.notice = "An earlier message."
        try await importRules("d.example,Work\n*.example.com,Work\n")
        #expect(model.activity.problem == "Row 2 has a problem, so no rules were added: a site cannot hold wildcards. "
            + "Its subdomains are always included.")
        #expect(model.notice == nil && stored.rules == rules && model.settings.rules == rules)
        await model.importRules(from: .failure(Problem("the file could not be chosen.")))
        #expect(model.activity.problem == "The file could not be chosen.")
    }

    @Test func exportWritesTheRulesInOrderAndSaysWhere() async throws {
        defer { app.remove() }
        _ = try await storeThreeRules()
        let csv = app.scene.outside.appendingPathComponent("export.csv")
        try app.scene.write("old", to: csv)
        await model.exportRules(to: csv)
        #expect(app.scene.text(of: csv) == "a.example,Work\r\nb.example,Personal\r\nc.example,Work,Personal\r\n")
        #expect(model.notice == "3 rules were exported to \(PlainText.path(csv)).")
    }

    @Test func rulesChangedSinceTheyWereShownStopImportAndExport() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        try stored.setRules([rules[1]], replacing: rules)
        try await importRules("d.example,Work\n")
        #expect(model.activity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        #expect(model.notice == nil && stored.rules == [rules[1]] && model.settings.rules == [rules[1]])
        try stored.setRules(rules, replacing: [rules[1]])
        let csv = app.scene.outside.appendingPathComponent("export.csv")
        await model.exportRules(to: csv)
        #expect(model.activity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        #expect(model.notice == nil && !app.scene.exists(csv))
    }

    @Test func theListGrowsWithItsRowsButNotForever() {
        defer { app.remove() }
        #expect(RuleLayout.listHeight(rows: 4, profiles: 2) < RuleLayout.listHeight(rows: 5, profiles: 2))
        #expect(RuleLayout.listHeight(rows: 4, profiles: 5) < RuleLayout.listHeight(rows: 4, profiles: 6))
        #expect(RuleLayout.listHeight(rows: 20, profiles: 2) == RuleLayout.listHeight(rows: 5000, profiles: 12))
        #expect([0, 1, 5, 9].map(RuleLayout.columns) == [1, 1, 5, 5])
    }

    @Test func rulesCanChangeOnlyWithARouterReadableRulesAndNoOtherWork() async throws {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.canChangeRules && model.moveRule(id(0), by: 1) == nil)
        await model.setInstalled(true)
        #expect(model.canChangeRules)
        #expect(app.longWork.begin(LinksModel.storing))
        #expect(model.canChangeRules)
        app.longWork.end()
        #expect(app.longWork.begin("Updating Brave"))
        #expect(!model.canChangeRules)
        app.longWork.end()
        try app.scene.write("not a rule\n", to: file)
        await model.refresh()
        #expect(!model.canChangeRules)
    }

    @Test func aChangeDuringOtherWorkIsRefusedAndKeepsWhatWasTyped() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        #expect(app.longWork.begin("Updating Brave"))
        model.type("d.example", in: id(0))
        await model.saveSite(in: id(0))?.value
        #expect(model.rulesActivity.problem == app.longWork.reasonToWait && stored.rules == rules)
        #expect(model.rows.all[0].typedSite == "d.example" && model.rows.all[0].problem == RuleRow.notSaved)
        app.longWork.end()
        await model.saveSite(in: id(0))?.value
        #expect(model.rulesActivity.problem == nil && model.rows.all[0].problem == nil)
        #expect(stored.rules == [try rule("d.example", "Work"), rules[1], rules[2]])
    }
}
