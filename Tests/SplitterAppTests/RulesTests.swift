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

    @Test func aNewRuleIsAddedAtTheEndWithItsProfilesInTheOrderTheyWereSelected() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.startAddingRule()
        let edit = try #require(model.ruleEdit)
        #expect(edit.title == "New Rule" && edit.choices.map(\.text) == ["Personal", "Work"] && !edit.canSave)
        edit.site = "https://GitHub.com/acme-org/"
        #expect(edit.siteProblem == nil && !edit.canSave)
        edit.choose(app.work, true)
        edit.choose(try app.scene.name("Personal"), true)
        #expect(edit.canSave)
        #expect(await edit.save())
        #expect(stored.rules == rules + [try rule("github.com/acme-org", "Work", "Personal")])
    }

    @Test func aSiteThatIsNotValidIsExplainedAndCannotBeSaved() async throws {
        defer { app.remove() }
        await model.refresh()
        model.startAddingRule()
        let edit = try #require(model.ruleEdit)
        edit.choose(app.work, true)
        #expect(edit.siteProblem == nil && !edit.canSave)
        edit.site = "*.example.com"
        #expect(edit.siteProblem == "A site cannot hold wildcards. Its subdomains are always included." && !edit.canSave)
        #expect(await !edit.save())
        #expect(edit.activity.problem == edit.siteProblem && !app.scene.exists(file))
    }

    @Test func editingChangesOnlyThatRuleAndKeepsAMissingProfileUntilItIsTurnedOff() async throws {
        defer { app.remove() }
        let (first, gone) = (try rule("a.example", "Work"), try app.scene.name("Gone"))
        try stored.setRules([first, try rule("b.example", "Gone", "Work")], replacing: [])
        await model.refresh()
        #expect(model.settings.label(of: gone) == "Gone (missing)" && model.settings.label(of: app.work) == "Work")
        model.startEditingRule(at: 1)
        let edit = try #require(model.ruleEdit)
        #expect(edit.title == "Edit Rule" && edit.site == "b.example" && edit.canSave)
        #expect(edit.choices.map(\.text) == ["Personal", "Work", "Gone"] && edit.label(of: gone) == "Gone (missing)")
        edit.site = "c.example"
        #expect(await edit.save())
        #expect(stored.rules == [first, try rule("c.example", "Gone", "Work")])
        await model.refresh()
        model.startEditingRule(at: 1)
        let next = try #require(model.ruleEdit)
        next.choose(gone, false)
        #expect(await next.save())
        #expect(stored.rules == [first, try rule("c.example", "Work")])
    }

    @Test func aProfileIsMissingForARuleOnlyWhenTheRouterCannotUseIt() async throws {
        defer { app.remove() }
        try app.scene.makeProfileAsTheBashInstallerDid("Client A")
        let (personal, clientA) = (try app.scene.name("Personal"), try app.scene.name("Client A"))
        try FileManager.default.removeItem(at: app.locations.launcher(of: app.work))
        await model.refresh()
        #expect(model.settings.order == [clientA, personal] && model.defaultProfileChoices == ["Client A", "Personal"])
        #expect(model.settings.ruleProfiles == [clientA, personal, app.work])
        #expect(model.settings.label(of: app.work) == "Work")
        try FileManager.default.removeItem(at: app.locations.appCopy(of: personal))
        try FileManager.default.removeItem(at: app.locations.data(of: clientA))
        await model.refresh()
        #expect([personal, clientA, app.work].map { model.settings.label(of: $0) }
            == ["Personal (missing)", "Client A (missing)", "Work"])
        model.startAddingRule()
        #expect(model.ruleEdit?.choices == [app.work])
        #expect(RouterPlaces(locations: app.locations).installedProfiles == [app.work])
    }

    @Test func aRuleIsRemovedAndAPositionWithoutARuleDoesNothing() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.selectedRule = 1
        await model.removeRule(at: nil)
        await model.removeRule(at: 3)
        model.startEditingRule(at: 3)
        #expect(stored.rules == rules && model.ruleEdit == nil)
        await model.removeRule(at: model.selectedRule)
        #expect(stored.rules == [rules[0], rules[2]] && model.settings.rules == stored.rules)
        #expect(model.selectedRule == nil)
    }

    @Test func rulesAreReorderedAndTheSelectionFollows() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        await model.moveRules(from: IndexSet(integer: 2), to: 0)
        #expect(stored.rules == [rules[2], rules[0], rules[1]] && model.selectedRule == 0)
        await model.moveRule(at: model.selectedRule, by: 1)
        #expect(stored.rules == [rules[0], rules[2], rules[1]] && model.selectedRule == 1)
        await model.moveRule(at: model.selectedRule, by: -1)
        #expect(stored.rules == [rules[2], rules[0], rules[1]] && model.selectedRule == 0)
        #expect(!model.canMoveRule(at: 0, by: -1) && model.canMoveRule(at: 0, by: 1))
        #expect(!model.canMoveRule(at: 2, by: 1) && !model.canMoveRule(at: nil, by: 1))
        #expect(!model.canMoveRule(at: 3, by: -1))
    }

    @Test func aFileWithALineTheAppCannotReadIsShownAsAProblemAndIsNotChanged() async throws {
        defer { app.remove() }
        let text = "site\ta.example\tWork\nnot a rule\n"
        try app.scene.write(text, to: file)
        await model.refresh()
        #expect(model.settings.rules == [try rule("a.example", "Work")])
        #expect(model.settings.rulesProblem?.hasPrefix("The rules cannot be changed or exported, because some lines in ") == true)
        await model.removeRule(at: 0)
        #expect(model.activity.problem == model.settings.rulesProblem && app.scene.text(of: file) == text)
    }

    @Test func rulesChangedWhileTheSheetIsOpenAreKept() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.startEditingRule(at: 0)
        let edit = try #require(model.ruleEdit)
        model.selectedRule = 0
        try stored.setRules([rules[1]], replacing: rules)
        edit.site = "d.example"
        #expect(await !edit.save())
        #expect(edit.activity.problem?.hasPrefix("The rules file was changed in the meantime.") == true)
        #expect(stored.rules == [rules[1]])
        await model.refresh()
        #expect(model.settings.rules == [rules[1]] && model.selectedRule == nil)
    }

    private func importRules(_ text: String) async throws {
        let csv = app.scene.outside.appendingPathComponent("import.csv")
        try app.scene.write(text, to: csv)
        await model.importRules(from: .success(csv))
    }

    @Test func importAddsRulesAndSaysHowManyWereAddedAndAlreadyThere() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        model.selectedRule = 1
        try await importRules("d.example,Work\na.example,Work\ne.example,Gone\n")
        #expect(model.settings.rules == rules + [try rule("d.example", "Work"), try rule("e.example", "Gone")])
        #expect(stored.rules == model.settings.rules && model.selectedRule == nil && model.activity.problem == nil)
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

    @Test func aLongListOfRulesDoesNotMakeThePaneEverTaller() {
        defer { app.remove() }
        #expect(LinksView.ruleListHeight(for: 2) < LinksView.ruleListHeight(for: 3))
        #expect(LinksView.ruleListHeight(for: 10) == LinksView.ruleListHeight(for: 5000))
    }

    @Test func aChangeWaitsForOtherWork() async throws {
        defer { app.remove() }
        let rules = try await storeThreeRules()
        #expect(app.longWork.begin("Updating Brave"))
        await model.removeRule(at: 0)
        #expect(model.activity.problem == app.longWork.reasonToWait && stored.rules == rules)
        app.longWork.end()
        await model.removeRule(at: 0)
        #expect(model.activity.problem == nil && stored.rules == [rules[1], rules[2]])
    }
}
