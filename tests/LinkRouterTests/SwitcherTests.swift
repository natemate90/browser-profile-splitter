import AppKit
import Testing
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct SwitcherChoicesTests {
    private let plain = BraveCopy(appPath: "/Applications/Brave Browser.app", dataPath: nil)

    private func copy(_ name: String) -> BraveCopy {
        BraveCopy(appPath: "/apps/Brave \(name).app", dataPath: "/data/\(name)")
    }

    private func copies(_ count: Int) -> [BraveCopy] {
        (1...count).map { copy("P\($0)") }
    }

    private func names(_ choices: [SwitcherChoice]) -> [String] {
        choices.map(\.copy.shortName)
    }

    @Test func listsInstalledProfilesAlsoThoseNotRunningWithTheProcessOfThoseThatRun() {
        let fallback = SwitcherChoice(copy: copy("Work"), pid: 7)
        let running = [fallback, SwitcherChoice(copy: copy("Lab"), pid: 9)]
        let choices = SwitcherChoices.list(installed: [copy("Lab"), copy("Personal"), copy("Work")], running: running,
                                           fallback: fallback)
        #expect(choices == [SwitcherChoice(copy: copy("Lab"), pid: 9), SwitcherChoice(copy: copy("Personal"), pid: nil),
                            fallback])
    }

    @Test func aRunningRegularBraveIsAddedAfterTheProfiles() {
        let fallback = SwitcherChoice(copy: copy("Work"), pid: 7)
        let running = [fallback, SwitcherChoice(copy: plain, pid: 3)]
        let choices = SwitcherChoices.list(installed: [copy("Work")], running: running, fallback: fallback)
        #expect(choices == [fallback, SwitcherChoice(copy: plain, pid: 3)])
        #expect(names(SwitcherChoices.list(installed: [copy("Work")], running: [fallback], fallback: fallback)) == ["Work"])
    }

    @Test func neverMoreThanNineChoices() {
        let fallback = SwitcherChoice(copy: copy("P2"), pid: 7)
        let running = [fallback, SwitcherChoice(copy: plain, pid: 3)]
        let choices = SwitcherChoices.list(installed: copies(12), running: running, fallback: fallback)
        #expect(names(choices) == (1...9).map { "P\($0)" })
        #expect(names(SwitcherChoices.list(installed: copies(8), running: running, fallback: fallback)).last == "Brave")
        #expect(SwitcherChoices.list(installed: copies(8), running: running, fallback: fallback).count == 9)
    }

    @Test func theDefaultIsAlwaysAmongTheChoicesAndTakesTheNinthPlaceWhenItWouldFallOff() {
        let fallback = SwitcherChoice(copy: copy("P12"), pid: 7)
        let choices = SwitcherChoices.list(installed: copies(12), running: [fallback], fallback: fallback)
        #expect(names(choices) == (1...8).map { "P\($0)" } + ["P12"])
        let plainFallback = SwitcherChoice(copy: plain, pid: 3)
        let withPlain = SwitcherChoices.list(installed: copies(9), running: [plainFallback], fallback: plainFallback)
        #expect(names(withPlain) == (1...8).map { "P\($0)" } + ["Brave"])
        let few = SwitcherChoices.list(installed: [], running: [fallback], fallback: fallback)
        #expect(few == [fallback])
    }

    @Test func itemsAreNumberedFromOneAndOnlyTheDefaultIsMarked() {
        let fallback = SwitcherChoice(copy: copy("Work"), pid: 7)
        let choices = [SwitcherChoice(copy: copy("Lab"), pid: nil), fallback, SwitcherChoice(copy: plain, pid: 3)]
        var asked: [String] = []
        let items = SwitcherChoices.items(showing: choices, fallback: fallback) { asked.append($0.shortName); return nil }
        #expect(items.map(\.number) == [1, 2, 3] && items.map(\.name) == ["Lab", "Work", "Brave"])
        #expect(items.map(\.isDefault) == [false, true, false] && asked == ["Lab", "Work", "Brave"])
    }
}

@Suite struct SwitcherKeyTests {
    private let numbers = [1, 2, 3]

    private func pick(_ keyCode: UInt16, typed: String? = nil, isRepeat: Bool = false,
                      modifiers: NSEvent.ModifierFlags = []) -> SwitcherPick? {
        SwitcherKey.pick(keyCode: keyCode, typed: typed, isRepeat: isRepeat, modifiers: modifiers, numbers: numbers)
    }

    @Test(arguments: [UInt16(36), 76, 49])
    func returnEnterAndSpaceOpenTheDefault(_ keyCode: UInt16) {
        #expect(pick(keyCode) == SwitcherPick(index: nil, picked: "enter"))
    }

    @Test func escapeCancels() {
        #expect(pick(53) == SwitcherPick(index: nil, picked: "cancel"))
    }

    @Test(arguments: [(UInt16(18), 0), (19, 1), (20, 2), (83, 0), (84, 1), (85, 2)])
    func aNumberKeyInTheTopRowOrOnTheNumberPadPicksThatEntry(_ keyCode: UInt16, _ index: Int) {
        #expect(pick(keyCode) == SwitcherPick(index: index, picked: "number"))
    }

    @Test func everyDigitFromOneToNineHasItsTwoKeys() {
        #expect(SwitcherKey.digitKeys.count == 18)
        #expect(Set(SwitcherKey.digitKeys.values) == Set(1...9))
        #expect((1...9).allSatisfy { digit in SwitcherKey.digitKeys.values.filter { $0 == digit }.count == 2 })
    }

    @Test func aTypedDigitCountsOnAKeyboardWhereTheKeyCodeIsNotADigit() {
        #expect(pick(0, typed: "2") == SwitcherPick(index: 1, picked: "number"))
        #expect(pick(0, typed: "0") == nil && pick(0, typed: "12") == nil && pick(0, typed: "a") == nil)
    }

    @Test func aNumberWithoutAnEntryDoesNothing() {
        #expect(pick(21) == nil && pick(25) == nil && pick(0, typed: "9") == nil && pick(0) == nil)
    }

    @Test func aHeldKeyOrAKeyWithCommandControlOrOptionDoesNothing() {
        #expect(pick(36, isRepeat: true) == nil && pick(18, isRepeat: true) == nil)
        for modifier in [NSEvent.ModifierFlags.command, .control, .option] {
            #expect(pick(36, modifiers: modifier) == nil && pick(53, modifiers: modifier) == nil)
        }
        #expect(pick(18, modifiers: .shift) == SwitcherPick(index: 0, picked: "number"))
        #expect(pick(83, modifiers: .numericPad) == SwitcherPick(index: 0, picked: "number"))
    }
}

@Suite struct ClickLogTests {
    let router: RouterScene
    let time = Date(timeIntervalSince1970: 1_900_000_000)

    init() throws {
        router = try RouterScene()
    }

    private var places: RouterPlaces { router.places }
    private var stamp: String { Timestamp.readable(time) }

    private func click(_ link: String) -> Click {
        Click(link: link, copy: "Brave Work", found: "record", way: "1", outcome: "sent-front-yes", picked: "none")
    }

    @Test func aLineKeepsTheFormatTheTroubleshootingPageDescribes() {
        defer { router.remove() }
        #expect(click("https://example.com").line(at: "2026-11-29 10:00:00")
            == "2026-11-29 10:00:00 link=https://example.com copy=\"Brave Work\" found=record way=1 "
            + "outcome=sent-front-yes picked=none\n")
    }

    @Test func appendsToTheLogAndKeepsTheNewestLineInLastClick() {
        defer { router.remove() }
        let log = ClickLog(places: places)
        log.record(click("https://example.com"), at: time)
        log.record(click("file://"), at: time)
        let first = click("https://example.com").line(at: stamp)
        let second = click("file://").line(at: stamp)
        #expect(router.text(of: places.log) == first + second)
        #expect(router.text(of: places.lastClick) == second)
        #expect(router.scene.permissions(of: places.log) == 0o600)
        #expect(router.scene.permissions(of: places.lastClick) == 0o600)
        #expect(router.scene.permissions(of: places.folder) == 0o700)
        #expect(places.log.path.hasSuffix("/BraveProfiles/router/router.log"))
        #expect(places.lastClick.path.hasSuffix("/BraveProfiles/router/last-click"))
    }

    @Test func aLogAboveHalfAMegabyteIsSetAsideOnce() throws {
        defer { router.remove() }
        try router.scene.write(String(repeating: "x", count: 512 * 1024 + 1), to: places.log)
        try router.scene.write("older", to: places.earlierLog)
        ClickLog(places: places).record(click("https://example.com"), at: time)
        #expect(router.text(of: places.earlierLog)?.count == 512 * 1024 + 1)
        #expect(router.text(of: places.log) == click("https://example.com").line(at: stamp))
    }

    @Test func aLinkTheRouterAcceptsIsLoggedWithoutItsPathOrQuery() throws {
        defer { router.remove() }
        let link = try #require(Link("https://example.com/private/page?token=secret"))
        ClickLog(places: places).record(link: link.summary, copy: "-", found: "-", way: "none", outcome: "cancelled",
                                        picked: "cancel")
        let written = try #require(router.text(of: places.log))
        #expect(written.contains(" link=https://example.com copy=\"-\" found=- way=none outcome=cancelled picked=cancel\n"))
        #expect(!written.contains("private") && !written.contains("secret"))
    }

    @Test func theCoffeeLinkIsTheAuthorsDonationPage() throws {
        defer { router.remove() }
        #expect(Router.coffeeAddress == "https://buymeacoffee.com/natemate90")
        #expect(try #require(Link(Router.coffeeAddress)).summary == "https://buymeacoffee.com")
    }
}
