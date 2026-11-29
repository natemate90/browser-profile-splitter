import AppKit
import SplitterCore

final class Router: @unchecked Sendable {
    static let coffeeAddress = "https://buymeacoffee.com/natemate90"

    private let places: RouterPlaces
    private let system: BraveSystem
    private let delivery: LinkDelivery
    private let tracker: Tracker
    private let inBackground: (@escaping () -> Void) -> Void
    @MainActor private var waiting: [Link] = []
    @MainActor private var choosing = false
    @MainActor private var panel: SwitcherPanel?
    @MainActor private var lastOtherApp: NSRunningApplication?
    @MainActor private var appBeforePanel: NSRunningApplication?

    init(places: RouterPlaces, system: BraveSystem, inBackground: @escaping (@escaping () -> Void) -> Void) {
        let tracker = Tracker(places: places)
        self.places = places
        self.system = system
        self.tracker = tracker
        self.inBackground = inBackground
        delivery = LinkDelivery(places: places, system: system, log: ClickLog(places: places), tracker: tracker)
    }

    convenience init(places: RouterPlaces) {
        let work = DispatchQueue(label: "local.brave-profiles.link-router.work", qos: .userInitiated,
                                 attributes: .concurrent)
        self.init(places: places, system: MacBraveSystem(places: places), inBackground: { work.async(execute: $0) })
    }

    @MainActor func noteActivation(_ app: NSRunningApplication) {
        if app.processIdentifier != getpid() { lastOtherApp = app }
        if let brave = MacBraveSystem(places: places).running(app) { noteUse(of: brave) }
    }

    func noteUse(of brave: RunningBrave) {
        tracker.note(brave.live)
    }

    @MainActor func accept(_ raw: String) {
        guard let link = Link(raw) else {
            return delivery.recordDropped(raw)
        }
        if choosing {
            waiting.append(link)
            return
        }
        let seconds = places.settings.switcherSeconds
        if seconds > 0, runningPaths(system.runningBraves()).count > 1 {
            choosing = true
            waiting = [link]
            inBackground {
                let (running, found) = self.delivery.findRunning()
                DispatchQueue.main.async { self.openSwitcher(running, found, seconds) }
            }
            return
        }
        inBackground { self.delivery.deliver(link) }
    }

    @MainActor private func giveFocusBack() {
        let earlier = appBeforePanel
        appBeforePanel = nil
        guard NSApp.isActive else { return }
        if let earlier, !earlier.isTerminated {
            NSApp.yieldActivation(to: earlier)
            if earlier.activate() { return }
        }
        NSApp.deactivate()
    }

    private func runningPaths(_ braves: [RunningBrave]) -> Set<String> {
        Set(braves.map { $0.copy.appPath })
    }

    @MainActor private func takeWaiting() -> [Link] {
        let links = waiting
        waiting = []
        choosing = false
        return links
    }

    @MainActor private func openSwitcher(_ running: RunningBrave?, _ found: String, _ seconds: Double) {
        let live = system.runningBraves()
        guard let running, runningPaths(live).count > 1 else {
            let links = takeWaiting()
            inBackground { for link in links { self.delivery.deliver(link) } }
            return
        }
        let fallback = SwitcherChoice(copy: running.copy, pid: running.pid)
        let everyRunning = live.map { SwitcherChoice(copy: $0.copy, pid: $0.pid) }
        let choices = SwitcherChoices.list(installed: BraveCopy.installed(in: places), running: everyRunning,
                                           fallback: fallback)
        let items = SwitcherChoices.items(showing: choices, fallback: fallback) {
            IconStore.icon(for: $0, in: places)
        }
        let made = SwitcherPanel(items: items, defaultName: fallback.copy.shortName,
                                 seconds: seconds) { [weak self] index, picked in
            self?.closeSwitcher(index.map { choices[$0] }, fallback, found, picked)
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

    @MainActor private func closeSwitcher(_ chosen: SwitcherChoice?, _ fallback: SwitcherChoice,
                                          _ found: String, _ picked: String) {
        panel = nil
        var links = takeWaiting()
        if picked == "coffee", let coffee = Link(Router.coffeeAddress) { links.append(coffee) }
        if picked == "cancel" {
            for link in links {
                delivery.record(link, copy: "-", found: "-", way: "none", outcome: "cancelled", picked: picked)
            }
            giveFocusBack()
            return
        }
        appBeforePanel = nil
        let target = chosen ?? fallback
        let how = chosen == nil ? found : "switcher"
        inBackground { self.delivery.deliver(links, to: target, found: how, picked: picked) }
    }
}
