import AppKit
@testable import LinkRouter

final class FakeSwitcherScreen: SwitcherScreen {
    struct Shown {
        let names: [String]
        let defaultName: String
        let seconds: Double
        let copy: () -> Void
        let close: (Int?, String) -> Void
    }

    private(set) var shown: [Shown] = []

    @MainActor func noteActivation(_ app: NSRunningApplication) {}

    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, seconds: Double,
                         copy: @escaping () -> Void, done: @escaping (Int?, String) -> Void) {
        shown.append(Shown(names: choices.map(\.copy.shortName), defaultName: fallback.copy.shortName,
                           seconds: seconds, copy: copy, close: done))
    }
}
