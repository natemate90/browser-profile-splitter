import AppKit
import SplitterCore

struct SwitcherAnswers {
    let copy: () -> Bool
    let always: (Int?, SitePattern) -> Bool
    let done: (Int?, String) -> Void
}

protocol SwitcherScreen {
    @MainActor func noteActivation(_ app: NSRunningApplication)
    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, sites: [SitePattern],
                         seconds: Double, answers: SwitcherAnswers)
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

    @MainActor func show(_ choices: [SwitcherChoice], fallback: SwitcherChoice, sites: [SitePattern],
                         seconds: Double, answers: SwitcherAnswers) {
        let items = SwitcherChoices.items(showing: choices, fallback: fallback) {
            IconStore.icon(for: $0, in: places)
        }
        let closing = SwitcherAnswers(copy: answers.copy, always: answers.always) { [weak self] index, picked in
            self?.close(picked)
            answers.done(index, picked)
        }
        let made = SwitcherPanel(items: items, defaultName: fallback.copy.shortName, sites: sites,
                                 seconds: seconds, answers: closing)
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
