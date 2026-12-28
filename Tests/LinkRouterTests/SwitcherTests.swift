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

    @Test func theChoicesOfARuleAreOnlyItsProfilesInItsOrder() {
        let fallback = SwitcherChoice(copy: copy("Work"), pid: nil)
        let running = [SwitcherChoice(copy: plain, pid: 3), SwitcherChoice(copy: copy("Lab"), pid: 9),
                       SwitcherChoice(copy: copy("Personal"), pid: 5)]
        let choices = SwitcherChoices.only([copy("Work"), copy("Personal")], running: running, fallback: fallback)
        #expect(choices == [fallback, SwitcherChoice(copy: copy("Personal"), pid: 5)])
    }

    @Test func aRuleNeverShowsMoreThanNineChoicesAndKeepsItsDefault() {
        let fallback = SwitcherChoice(copy: copy("P12"), pid: nil)
        let choices = SwitcherChoices.only(copies(12), running: [], fallback: fallback)
        #expect(names(choices) == (1...8).map { "P\($0)" } + ["P12"])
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

    @Test func cCopiesAloneOrWithCommand() {
        #expect(pick(8) == SwitcherPick(index: nil, picked: "copy"))
        #expect(pick(8, modifiers: .command) == SwitcherPick(index: nil, picked: "copy"))
    }

    @Test func commandWithAnotherKeyAndCWithOptionOrControlDoNothing() {
        #expect(pick(53, modifiers: .command) == nil && pick(8, modifiers: .option) == nil)
        #expect(pick(8, modifiers: .control) == nil && pick(8, modifiers: [.command, .option]) == nil)
        #expect(pick(8, isRepeat: true) == nil)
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
        #expect(pick(0, typed: "0") == nil && pick(0, typed: "12") == nil && pick(0, typed: "b") == nil)
    }

    @Test func aTicksTheNextSiteAlsoWhereTheLetterSitsOnAnotherKey() {
        #expect(pick(0, typed: "a") == SwitcherPick(index: nil, picked: "always"))
        #expect(pick(12, typed: "A", modifiers: .shift) == SwitcherPick(index: nil, picked: "always"))
        #expect(pick(0, typed: "a", isRepeat: true) == nil && pick(0, typed: "a", modifiers: .command) == nil)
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

@Suite struct SwitcherCountdownTests {
    @Test func itRunsOutAfterItsSeconds() {
        var countdown = SwitcherCountdown(seconds: 2)
        countdown.pass(1)
        #expect(countdown.fractionLeft == 0.5 && !countdown.isOver)
        countdown.pass(1)
        #expect(countdown.fractionLeft == 0 && countdown.isOver)
    }

    @Test func onceStoppedItNeverRunsAgain() {
        var countdown = SwitcherCountdown(seconds: 2)
        countdown.pass(1)
        countdown.stop()
        countdown.pass(60)
        #expect(countdown.isStopped && countdown.fractionLeft == 0.5 && !countdown.isOver)
    }
}

@Suite struct SwitcherProofTests {
    private func proof(after elapsed: Double, reducesMotion: Bool = false) -> SwitcherProof {
        SwitcherProof(elapsed: elapsed, reducesMotion: reducesMotion)
    }

    @Test func theTickDrawsItselfInAQuarterOfASecondAndTheTextFollows() {
        let start = proof(after: 0)
        #expect(start.fade == 0 && start.tickDrawn == 0 && start.textShown == 0)
        let halfway = proof(after: 0.125)
        #expect(halfway.fade == 1 && halfway.tickDrawn == 0.75 && halfway.textShown == 0)
        let drawn = proof(after: 0.25)
        #expect(drawn.tickDrawn == 1 && drawn.textShown > 0 && drawn.textShown < 1)
        #expect(proof(after: 0.36).textShown == 1)
    }

    @Test func thePanelClosesSixTenthsOfASecondAfterTheTick() {
        #expect(!proof(after: 0.84).isOver && proof(after: 0.86).isOver)
    }

    @Test func withReducedMotionTickAndTextAreThereAtOnceAndThePanelStaysAsLong() {
        let start = proof(after: 0, reducesMotion: true)
        #expect(start.fade == 1 && start.tickDrawn == 1 && start.textShown == 1 && !start.isOver)
        #expect(!proof(after: 0.84, reducesMotion: true).isOver && proof(after: 0.86, reducesMotion: true).isOver)
    }
}
