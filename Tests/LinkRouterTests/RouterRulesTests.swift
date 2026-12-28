import Foundation
import Testing
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

final class HeldWork {
    private(set) var blocks: [() -> Void] = []

    func hold(_ block: @escaping () -> Void) {
        blocks.append(block)
    }

    func run() {
        let held = blocks
        blocks = []
        held.forEach { $0() }
    }
}

@MainActor
@Suite struct RouterRulesTests {
    let scene: RouterScene
    let system = FakeBraveSystem()
    let screen = FakeSwitcherScreen()
    let clipboard = FakeLinkClipboard()
    let router: Router
    let work: RunningBrave
    let personal: RunningBrave
    let clientA: RunningBrave

    init() throws {
        scene = try RouterScene()
        router = Router(places: scene.places, system: system, screen: screen, clipboard: clipboard,
                        inBackground: { $0() })
        work = RunningBrave(pid: 101, copy: try scene.makeProfile("Work"))
        personal = RunningBrave(pid: 102, copy: try scene.makeProfile("Personal"))
        clientA = RunningBrave(pid: 103, copy: try scene.makeProfile("Client A"))
        try scene.writeSetting("switcher-seconds", "3\n")
    }

    private var log: [String] { (scene.text(of: scene.places.log) ?? "").split(separator: "\n").map(String.init) }
    private var lastClick: String { scene.text(of: scene.places.lastClick) ?? "" }

    private func writeRules(_ rules: String...) throws {
        try scene.writeSetting("rules", rules.map { "site\t\($0)\n" }.joined())
    }

    private func settle() async {
        for _ in 1...6 {
            await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { next.resume() }
            }
        }
    }

    private func accept(_ links: String...) async {
        links.forEach { router.accept($0) }
        await settle()
    }

    private func close(_ position: Int, _ index: Int?, _ picked: String) async throws {
        try #require(screen.shown.indices.contains(position))
        screen.shown[position].close(index, picked)
        await settle()
    }

    private func copy(_ position: Int) throws {
        try #require(screen.shown.indices.contains(position))
        #expect(screen.shown[position].copy())
    }

    @Test func aRuleWithOneProfileOpensThereWithoutTheSwitcher() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork")
        system.running = [work, personal]
        router.noteUse(of: personal)
        await accept("https://github.com/acme-org/repo")
        #expect(screen.shown.isEmpty && system.sent == ["101 https://github.com/acme-org/repo"])
        #expect(lastClick.contains(" found=only-one-in-rule ") && lastClick.hasSuffix(" picked=none rule=site\n"))
    }

    @Test func aRuleWithOneProfileStartsItWhenItIsNotRunning() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork")
        system.running = [personal, clientA]
        await accept("https://github.com/acme-org/repo")
        #expect(screen.shown.isEmpty && system.sent.isEmpty)
        #expect(system.starts.map(\.app) == [work.copy.appPath])
        #expect(system.starts.first?.arguments.last == "https://github.com/acme-org/repo")
    }

    @Test func theFirstMatchingRuleWins() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork", "github.com\tPersonal", "github.com\tClient A")
        system.running = [work, personal, clientA]
        await accept("https://github.com/acme-org", "https://github.com/acme-org/../other", "https://gist.github.com/")
        #expect(system.sent == ["101 https://github.com/acme-org", "102 https://github.com/acme-org/../other",
                                "102 https://gist.github.com/"])
    }

    @Test func aChangedOrRemovedRulesFileCountsAtTheNextLink() async throws {
        defer { scene.remove() }
        system.running = [work]
        try writeRules("example.com\tPersonal")
        await accept("https://example.com/a")
        try writeRules("example.com\tClient A")
        await accept("https://example.com/b")
        #expect(system.starts.map(\.app) == [personal.copy.appPath, clientA.copy.appPath] && system.sent.isEmpty)
        try FileManager.default.removeItem(at: scene.places.folder.appendingPathComponent("rules"))
        await accept("https://example.com/c")
        #expect(system.sent == ["101 https://example.com/c"] && system.starts.count == 2)
    }

    @Test func theLastOfFiveThousandRulesIsFound() async throws {
        defer { scene.remove() }
        let others = (1..<5000).map { "site\tsite\($0).example.com/team/project\tWork\tPersonal\n" }
        try scene.writeSetting("rules", others.joined() + "site\texample.org\tClient A\n")
        system.running = [work, clientA]
        await accept("https://example.org/a")
        #expect(system.sent == ["103 https://example.org/a"])
    }

    @Test func aRuleWithSeveralProfilesShowsOnlyThoseEvenWhenNoneOfThemRuns() async throws {
        defer { scene.remove() }
        try scene.makePlainBrave()
        try writeRules("example.com\tWork\tPersonal")
        system.running = [RunningBrave(pid: 99, copy: scene.plainBrave)]
        await accept("https://example.com/a")
        #expect(screen.shown.map(\.names) == [["Work", "Personal"]] && screen.shown.first?.defaultName == "Work")
        #expect(screen.shown.first?.seconds == 3 && system.sent.isEmpty && system.starts.isEmpty)
        try await close(0, nil, "timeout")
        #expect(system.sent.isEmpty && system.starts.map(\.app) == [work.copy.appPath])
        #expect(lastClick.contains(" found=first-in-rule ") && lastClick.hasSuffix(" picked=timeout rule=site\n"))
    }

    @Test func theDefaultOfARuleIsTheProfileOfTheRuleThatWasUsedLast() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tWork\tPersonal")
        system.running = [work, clientA]
        router.noteUse(of: work)
        router.noteUse(of: personal)
        router.noteUse(of: clientA)
        await accept("https://example.com/a")
        #expect(screen.shown.map(\.names) == [["Work", "Personal"]] && screen.shown.first?.defaultName == "Personal")
        try await close(0, nil, "timeout")
        #expect(system.sent.isEmpty && system.starts.map(\.app) == [personal.copy.appPath])
        #expect(lastClick.contains(" found=record "))
    }

    @Test func withoutARecordTheSavedFileNamesTheDefaultOfARuleWhenItIsInTheRule() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tWork\tPersonal")
        try scene.writeSetting("last-used", personal.copy.appPath + "\n")
        await accept("https://example.com/a")
        try await close(0, nil, "enter")
        #expect(system.starts.map(\.app) == [personal.copy.appPath] && lastClick.contains(" found=saved-file "))
        try scene.writeSetting("last-used", clientA.copy.appPath + "\n")
        await accept("https://example.com/b")
        try await close(1, nil, "enter")
        #expect(system.starts.last?.app == work.copy.appPath && lastClick.contains(" found=first-in-rule "))
    }

    @Test func withTheSwitcherOffARuleWithSeveralProfilesOpensItsDefaultAtOnce() async throws {
        defer { scene.remove() }
        try scene.writeSetting("switcher-seconds", "0\n")
        try writeRules("example.com\tWork\tPersonal")
        system.running = [work, personal, clientA]
        await accept("https://example.com/a")
        router.noteUse(of: personal)
        router.noteUse(of: clientA)
        await accept("https://example.com/b")
        #expect(screen.shown.isEmpty && system.sent == ["101 https://example.com/a", "102 https://example.com/b"])
        #expect(lastClick.hasSuffix(" picked=none rule=site\n"))
    }

    @Test func missingProfilesAreLeftOutAndARuleWithoutAnyIsSkipped() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tGone", "example.com\tGone\tPersonal")
        system.running = [work, personal]
        await accept("https://example.com/a")
        #expect(screen.shown.isEmpty && system.sent == ["102 https://example.com/a"])
        #expect(lastClick.hasSuffix(" rule=site\n"))
    }

    @Test func whenEveryMatchingRuleIsSkippedTheClickGoesOnAsUsualAndTheLogSaysWhy() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tGone")
        system.running = [work]
        await accept("https://example.com/a")
        #expect(system.sent == ["101 https://example.com/a"])
        #expect(lastClick.contains(" found=only-one-running ") && lastClick.hasSuffix(" rule=missing-profile\n"))
    }

    @Test func aLinkWithoutARuleShowsEveryProfileAsBefore() async throws {
        defer { scene.remove() }
        try writeRules("github.com\tWork")
        system.running = [work, personal]
        router.noteUse(of: work)
        await accept("https://other.example/a", "https://other.example/b")
        #expect(screen.shown.map(\.names) == [["Client A", "Personal", "Work"]])
        #expect(screen.shown.first?.defaultName == "Work")
        try await close(0, 1, "number")
        #expect(system.sent == ["102 https://other.example/a", "102 https://other.example/b"])
        #expect(log.count == 2 && log.allSatisfy { $0.hasSuffix(" found=switcher way=1 outcome=sent-front-yes "
            + "picked=number rule=none") })
    }

    @Test func anEncodedPercentSignDoesNotSendALinkToALowerRule() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork", "github.com\tPersonal")
        system.running = [work, personal]
        await accept("https://github.com/acme-org/wiki/100%25-coverage")
        #expect(system.sent == ["101 https://github.com/acme-org/wiki/100%25-coverage"])
        #expect(lastClick.hasSuffix(" rule=site\n"))
    }

    @Test(arguments: ["/acme-org/%FF", "/acme-org/..%2Fother", "/x/..%2Fother/acme-org/repo", "/other/%252e%252e/a"],
          ["Work", "Gone"])
    func noLowerRuleTakesALinkWithAnUnclearPath(_ path: String, _ profile: String) async throws {
        defer { scene.remove() }
        try writeRules("example.com/a\tWork", "github.com/acme-org\t\(profile)", "github.com\tPersonal")
        system.running = [clientA]
        await accept("https://github.com" + path)
        #expect(system.sent == ["103 https://github.com" + path] && system.starts.isEmpty)
        #expect(lastClick.hasSuffix(" rule=none\n"))
    }

    @Test func aRuleWithoutAPathTakesALinkWithAnUnclearPathWhenNoPathRuleOfThatHostIsAboveIt() async throws {
        defer { scene.remove() }
        try writeRules("example.com/a\tWork", "github.com\tPersonal", "github.com/acme-org\tWork")
        system.running = [personal, clientA]
        await accept("https://github.com/acme-org/..%2Fother")
        #expect(system.sent == ["102 https://github.com/acme-org/..%2Fother"])
        #expect(lastClick.hasSuffix(" rule=site\n"))
    }

    @Test(arguments: ["number", "timeout", "click", "enter", "coffee"])
    func linksThatNeedNoSwitcherWaitForItToCloseAndKeepTheirOwnProfile(_ picked: String) async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork", "example.com\tPersonal\tWork")
        system.running = [clientA]
        await accept("https://example.com/1")
        await accept("https://github.com/acme-org/2", "https://other.example/3", "https://github.com/acme-org/4")
        #expect(screen.shown.count == 1 && system.sent.isEmpty && system.starts.isEmpty && log.isEmpty)
        system.running = [personal, clientA, work]
        router.noteUse(of: personal)
        try await close(0, picked == "number" || picked == "click" ? 0 : nil, picked)
        let coffee = picked == "coffee" ? ["102 " + Router.coffeeAddress] : []
        let waited = ["101 https://github.com/acme-org/2", "103 https://other.example/3",
                      "101 https://github.com/acme-org/4"]
        let expected: [String] = ["102 https://example.com/1"] + coffee + waited
        #expect(system.sent == expected)
        #expect(system.starts.isEmpty && screen.shown.count == 1 && log.count == 4 + coffee.count)
    }

    @Test func cancelStillHandsOverTheLinksThatNeedNoSwitcher() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork")
        system.running = [work, personal]
        await accept("https://other.example/1")
        await accept("https://github.com/acme-org/2", "https://github.com/acme-org/3")
        #expect(system.sent.isEmpty)
        try await close(0, nil, "cancel")
        #expect(system.sent == ["101 https://github.com/acme-org/2", "101 https://github.com/acme-org/3"])
        #expect(log.count == 3 && log.filter { $0.contains(" outcome=cancelled ") }.count == 1)
        await accept("https://github.com/acme-org/4")
        #expect(system.sent.last == "101 https://github.com/acme-org/4" && system.sent.count == 3)
    }

    @Test func aWaitingLinkStartsTheProfileItWouldHaveStartedWhenItWasClicked() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork")
        try scene.writeSetting("last-used", clientA.copy.appPath + "\n")
        await accept("https://example.com/1", "https://other.example/2")
        system.running = [personal]
        router.noteUse(of: personal)
        try await close(0, 0, "number")
        #expect(system.sent == ["102 https://example.com/1"] && system.starts.map(\.app) == [clientA.copy.appPath])
        #expect(system.starts.first?.arguments.last == "https://other.example/2" && log.count == 2)
    }

    @Test func aLinkThatWaitsNeverAsksWhichWindowIsInFrontWhileTheSwitcherIsOpen() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork")
        try scene.writeSetting("last-used", clientA.copy.appPath + "\n")
        system.running = [work, clientA]
        system.frontmostProcess = work.pid
        await accept("https://example.com/1")
        try scene.writeSetting("switcher-seconds", "0\n")
        await accept("https://other.example/2")
        #expect(system.sent.isEmpty && system.frontmostQuestions == 0)
        try await close(0, 1, "number")
        #expect(system.sent == ["101 https://example.com/1", "103 https://other.example/2"])
        #expect(system.frontmostQuestions == 0)
    }

    @Test func linksThatNeedNoSwitcherAreHandedOverBeforeTheNextSwitcherOpens() async throws {
        defer { scene.remove() }
        let held = HeldWork()
        let router = Router(places: scene.places, system: system, screen: screen, clipboard: clipboard,
                            inBackground: held.hold)
        try writeRules("github.com/acme-org\tWork", "example.com\tPersonal\tWork")
        system.running = [work, personal, clientA]
        router.accept("https://other.example/1")
        router.accept("https://github.com/acme-org/2")
        router.accept("https://example.com/3")
        #expect(held.blocks.count == 1 && screen.shown.isEmpty)
        held.run()
        await settle()
        #expect(screen.shown.count == 1 && held.blocks.isEmpty && system.sent.isEmpty)
        try await close(0, 0, "number")
        #expect(screen.shown.count == 1 && held.blocks.count == 1 && system.sent.isEmpty)
        held.run()
        let sent = ["103 https://other.example/1", "101 https://github.com/acme-org/2"]
        #expect(system.sent == sent && screen.shown.count == 1)
        await settle()
        held.run()
        await settle()
        #expect(screen.shown.map(\.names) == [["Client A", "Personal", "Work"], ["Personal", "Work"]])
        router.accept("https://github.com/acme-org/4")
        #expect(system.sent == sent && held.blocks.isEmpty)
    }

    @Test func whenAPreparedSwitcherIsNotNeededEveryWaitingLinkIsHandedOver() async throws {
        defer { scene.remove() }
        let held = HeldWork()
        let router = Router(places: scene.places, system: system, screen: screen, clipboard: clipboard,
                            inBackground: held.hold)
        try writeRules("github.com/acme-org\tWork")
        system.running = [work, personal]
        router.accept("https://other.example/1")
        router.accept("https://github.com/acme-org/2")
        system.running = [personal]
        held.run()
        await settle()
        #expect(screen.shown.isEmpty && system.sent.isEmpty && system.starts.isEmpty)
        held.run()
        await settle()
        #expect(system.sent == ["102 https://other.example/1"] && system.starts.map(\.app) == [work.copy.appPath])
        #expect(system.starts.first?.arguments.last == "https://github.com/acme-org/2" && log.count == 2)
        router.accept("https://other.example/3")
        #expect(held.blocks.count == 1)
        held.run()
        #expect(system.sent.last == "102 https://other.example/3" && log.count == 3)
    }

    @Test func linksThatArriveWhileTheSwitcherIsOpenWaitForTheirOwnAndNoneIsLost() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork", "chat.example\tWork\tClient A")
        system.running = [work, personal, clientA]
        await accept("https://other.example/1")
        await accept("https://example.com/2", "https://chat.example/3", "https://other.example/4",
                     "https://example.com/5")
        #expect(screen.shown.map(\.names) == [["Client A", "Personal", "Work"]] && system.sent.isEmpty)
        try await close(0, 0, "number")
        #expect(system.sent == ["103 https://other.example/1", "103 https://other.example/4"])
        #expect(screen.shown.count == 2 && screen.shown.last?.names == ["Personal", "Work"])
        await accept("https://example.com/6")
        try await close(1, 0, "click")
        #expect(system.sent.dropFirst(2) == ["102 https://example.com/2", "102 https://example.com/5",
                                             "102 https://example.com/6"])
        #expect(screen.shown.count == 3 && screen.shown.last?.names == ["Work", "Client A"])
        try await close(2, 0, "number")
        #expect(system.sent.dropFirst(5) == ["101 https://chat.example/3"])
        #expect(screen.shown.count == 3 && log.count == 6)
    }

    @Test func cancelDropsOnlyTheLinksOfTheSwitcherOnScreen() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork")
        system.running = [work, personal]
        await accept("https://example.com/1", "https://other.example/2", "https://example.com/3")
        try await close(0, nil, "cancel")
        #expect(system.sent.isEmpty && log.count == 2)
        #expect(log.allSatisfy { $0.hasSuffix(" outcome=cancelled picked=cancel rule=site") })
        #expect(screen.shown.map(\.names) == [["Personal", "Work"], ["Client A", "Personal", "Work"]])
        try await close(1, 2, "number")
        #expect(system.sent == ["101 https://other.example/2"] && log.last?.hasSuffix(" rule=none") == true)
    }

    @Test func copyPutsTheWholeLinkOnTheClipboardAndOpensItNowhere() async throws {
        defer { scene.remove() }
        system.running = [work, personal]
        await accept("https://example.com/private/page?token=secret")
        try copy(0)
        #expect(clipboard.texts == ["https://example.com/private/page?token=secret"] && log.isEmpty)
        try await close(0, nil, "copy")
        #expect(clipboard.texts.count == 1 && system.sent.isEmpty && system.starts.isEmpty)
        #expect(log.count == 1 && log.first?.hasSuffix(" link=https://example.com copy=\"-\" found=- way=none "
            + "outcome=copied picked=copy rule=none") == true)
        #expect(log.allSatisfy { !$0.contains("private") && !$0.contains("secret") })
    }

    @Test func aWriteThatTheClipboardRefusesIsToldToThePanelAndNothingIsRecordedAsCopied() async throws {
        defer { scene.remove() }
        system.running = [work, personal]
        await accept("https://other.example/1")
        clipboard.refuses = true
        #expect(try #require(screen.shown.first).copy() == false)
        #expect(clipboard.texts.isEmpty && log.isEmpty)
        await accept("https://other.example/2")
        clipboard.refuses = false
        try copy(0)
        clipboard.refuses = true
        await accept("https://other.example/3")
        try await close(0, nil, "copy")
        #expect(clipboard.texts == ["https://other.example/1\nhttps://other.example/2"] && system.sent.isEmpty)
        #expect(log.count == 3 && log.allSatisfy { $0.contains(" outcome=copy-failed picked=copy ") })
    }

    @Test func linksThatShareTheSwitcherAreCopiedOnOneLineEach() async throws {
        defer { scene.remove() }
        system.running = [work, personal]
        await accept("https://other.example/1", "https://other.example/2")
        try copy(0)
        try await close(0, nil, "copy")
        #expect(clipboard.texts == ["https://other.example/1\nhttps://other.example/2"])
        #expect(system.sent.isEmpty && system.starts.isEmpty && screen.shown.count == 1)
        #expect(log.count == 2 && log.allSatisfy { $0.hasSuffix(" outcome=copied picked=copy rule=none") })
    }

    @Test func aLinkThatJoinsWhileTheTickShowsIsOnTheClipboardAfterTheClose() async throws {
        defer { scene.remove() }
        system.running = [work, personal]
        await accept("https://other.example/1")
        try copy(0)
        await accept("https://other.example/2")
        #expect(clipboard.texts == ["https://other.example/1"] && screen.shown.count == 1)
        try await close(0, nil, "copy")
        #expect(clipboard.texts == ["https://other.example/1", "https://other.example/1\nhttps://other.example/2"])
        #expect(system.sent.isEmpty && log.count == 2 && log.allSatisfy { $0.contains(" outcome=copied ") })
    }

    @Test func copyTakesOnlyTheLinksOfTheSwitcherOnScreenAndTheOthersGoOn() async throws {
        defer { scene.remove() }
        try writeRules("github.com/acme-org\tWork", "example.com\tPersonal\tWork")
        system.running = [work, personal]
        await accept("https://other.example/1")
        await accept("https://github.com/acme-org/2", "https://example.com/3")
        try copy(0)
        try await close(0, nil, "copy")
        #expect(clipboard.texts == ["https://other.example/1"])
        #expect(system.sent == ["101 https://github.com/acme-org/2"] && screen.shown.count == 2)
        try copy(1)
        try await close(1, nil, "copy")
        #expect(clipboard.texts == ["https://other.example/1", "https://example.com/3"])
        #expect(system.sent.count == 1 && log.filter { $0.contains(" outcome=copied picked=copy ") }.count == 2)
    }

    @Test func waitingLinksOpenInTheirOwnDefaultWhenTheSwitcherIsTurnedOffMeanwhile() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork")
        system.running = [work, personal, clientA]
        router.noteUse(of: clientA)
        await accept("https://other.example/1", "https://example.com/2")
        try scene.writeSetting("switcher-seconds", "0\n")
        try await close(0, nil, "timeout")
        #expect(screen.shown.count == 1)
        #expect(system.sent == ["103 https://other.example/1", "102 https://example.com/2"])
    }

    @Test func anAlwaysAnswerStoresARuleThatTakesTheNextLink() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tWork")
        system.running = [work, personal]
        router.noteUse(of: work)
        await accept("https://github.com/acme-org/1")
        let shown = try #require(screen.shown.first)
        #expect(shown.sites == ["github.com/acme-org", "github.com"])
        let index = try #require(shown.names.firstIndex(of: "Personal"))
        #expect(shown.always(index, try SitePattern("github.com/acme-org")))
        try await close(0, index, "always")
        await accept("https://github.com/acme-org/2")
        #expect(screen.shown.count == 1)
        #expect(system.sent == ["102 https://github.com/acme-org/1", "102 https://github.com/acme-org/2"])
        #expect(scene.places.settings.rules.map(\.site.text) == ["example.com", "github.com/acme-org"])
    }

    @Test func anAlwaysAnswerWithoutAnEntryMeansTheDefault() async throws {
        defer { scene.remove() }
        system.running = [work, personal]
        router.noteUse(of: work)
        await accept("https://example.com/1")
        #expect(try #require(screen.shown.first).always(nil, try SitePattern("example.com")))
        #expect(scene.places.settings.rules.first?.profiles.map(\.text) == ["Work"])
    }

    @Test func aRuleThatCannotBeStoredIsRefusedAndLogged() async throws {
        defer { scene.remove() }
        try scene.writeSetting("rules", "not a rule\n")
        system.running = [work, personal]
        await accept("https://example.com/1")
        #expect(try !#require(screen.shown.first).always(0, try SitePattern("example.com")))
        #expect(lastClick.contains(" outcome=rule-not-stored picked=always "))
        #expect(scene.places.settings.rulesText == "not a rule\n" && system.sent.isEmpty)
    }

    @Test func theRegularBraveCannotGetARule() async throws {
        defer { scene.remove() }
        try scene.makePlainBrave()
        let plain = RunningBrave(pid: 104, copy: scene.plainBrave)
        system.running = [work, plain]
        await accept("https://example.com/1")
        let shown = try #require(screen.shown.first)
        let index = try #require(shown.names.firstIndex(of: "Brave"))
        #expect(!shown.always(index, try SitePattern("example.com")) && scene.places.settings.rules.isEmpty)
    }

    @Test func theCoffeePageOpensNextToTheLinkInTheDefaultOfTheRule() async throws {
        defer { scene.remove() }
        try writeRules("example.com\tPersonal\tWork", "buymeacoffee.com\tClient A")
        system.running = [work, personal, clientA]
        router.noteUse(of: clientA)
        await accept("https://example.com/1")
        try await close(0, nil, "coffee")
        #expect(system.sent == ["102 https://example.com/1", "102 " + Router.coffeeAddress])
        #expect(log.map { $0.hasSuffix(" rule=site") } == [true, false] && log.last?.hasSuffix(" rule=none") == true)
    }

    @Test func theLogNeverHoldsAPatternOrAPath() async throws {
        defer { scene.remove() }
        try writeRules("example.com/private\tWork", "example.com/gone\tGone")
        system.running = [work]
        await accept("https://chat.example.com/private/page?token=secret", "https://chat.example.com/gone")
        #expect(log.count == 2 && log.allSatisfy { $0.contains(" link=https://chat.example.com ") })
        #expect(log.allSatisfy { !$0.contains("/private") && !$0.contains("/gone") && !$0.contains("secret") })
    }
}
