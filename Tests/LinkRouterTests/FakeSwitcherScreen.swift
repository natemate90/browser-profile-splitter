import AppKit
@testable import SplitterCore
@testable import LinkRouter

final class FakeSwitcherScreen: SwitcherScreen {
    struct Shown {
        let names: [String]
        let defaultName: String
        let seconds: Double
        let sites: [String]
        let copy: () -> Bool
        let always: (Int?, SitePattern) -> Bool
        let close: (Int?, String) -> Void
    }

    private(set) var shown: [Shown] = []

    @MainActor func noteActivation(_ app: NSRunningApplication) {}

    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, sites: [SitePattern],
                         seconds: Double, answers: SwitcherAnswers) {
        shown.append(Shown(names: choices.map(\.copy.shortName), defaultName: fallback.copy.shortName,
                           seconds: seconds, sites: sites.map(\.text), copy: answers.copy,
                           always: answers.always, close: answers.done))
    }
}
