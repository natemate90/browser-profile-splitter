import AppKit
import SplitterCore

protocol SwitcherScreen {
    @MainActor func noteActivation(_ app: NSRunningApplication)
    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, seconds: Double,
                         copy: @escaping () -> Bool, done: @escaping (Int?, String) -> Void)
}

final class MacSwitcherScreen: SwitcherScreen {
    private let places: RouterPlaces
    @MainActor private var panel: SwitcherPanel?
    @MainActor private var lastOtherApp: NSRunningApplication?
    @MainActor private var appBeforePanel: NSRunningApplication?

    init(places: RouterPlaces) {
        self.places = places
    }

    @MainActor func noteActivation(_ app: NSRunningApplication) {
        if app.processIdentifier != getpid() { lastOtherApp = app }
    }

    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, seconds: Double,
                         copy: @escaping () -> Bool, done: @escaping (Int?, String) -> Void) {
        let items = SwitcherChoices.items(showing: choices, fallback: fallback) {
            IconStore.icon(for: $0, in: places)
        }
        let made = SwitcherPanel(items: items, defaultName: fallback.copy.shortName,
                                 seconds: seconds, copy: copy) { [weak self] index, picked in
            self?.close(picked)
            done(index, picked)
        }
        panel = made
        let front = NSWorkspace.shared.frontmostApplication
        if let front, front.processIdentifier != getpid() {
            appBeforePanel = front
        } else {
            appBeforePanel = lastOtherApp
        }
        made.present()
    }

    @MainActor private func close(_ picked: String) {
        panel = nil
        if Router.outcomesThatOpenNothing[picked] != nil { giveFocusBack() }
        appBeforePanel = nil
    }

    @MainActor private func giveFocusBack() {
        guard NSApp.isActive else { return }
        if let earlier = appBeforePanel, !earlier.isTerminated {
            NSApp.yieldActivation(to: earlier)
            if earlier.activate() { return }
        }
        NSApp.deactivate()
    }
}
