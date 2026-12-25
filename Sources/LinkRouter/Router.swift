import AppKit
import SplitterCore

final class Router: @unchecked Sendable {
    static let coffeeAddress = "https://buymeacoffee.com/natemate90"
    static let outcomesThatOpenNothing = ["cancel": "cancelled", "copy": "copied"]
    static let outcomeOfARefusedCopy = "copy-failed"

    private let places: RouterPlaces
    private let system: BraveSystem
    private let screen: SwitcherScreen
    private let clipboard: LinkClipboard
    private let delivery: LinkDelivery
    private let tracker: Tracker
    private let inBackground: (@escaping () -> Void) -> Void
    @MainActor private var waiting = SwitcherQueue()
    @MainActor private var rules = RememberedRules()
    @MainActor private var linksOnClipboard = 0

    init(places: RouterPlaces, system: BraveSystem, screen: SwitcherScreen, clipboard: LinkClipboard,
         inBackground: @escaping (@escaping () -> Void) -> Void) {
        let tracker = Tracker(places: places)
        self.places = places
        self.system = system
        self.screen = screen
        self.clipboard = clipboard
        self.tracker = tracker
        self.inBackground = inBackground
        delivery = LinkDelivery(places: places, system: system, log: ClickLog(places: places), tracker: tracker)
    }

    convenience init(places: RouterPlaces) {
        let work = DispatchQueue(label: "local.brave-profiles.link-router.work", qos: .userInitiated,
                                 attributes: .concurrent)
        self.init(places: places, system: MacBraveSystem(places: places), screen: MacSwitcherScreen(places: places),
                  clipboard: MacLinkClipboard(), inBackground: { work.async(execute: $0) })
    }

    @MainActor func noteActivation(_ app: NSRunningApplication) {
        screen.noteActivation(app)
        if let brave = MacBraveSystem(places: places).running(app) { noteUse(of: brave) }
    }

    func noteUse(of brave: RunningBrave) {
        tracker.note(brave.live)
    }

    @MainActor func accept(_ raw: String) {
        guard var link = Link(raw) else {
            return delivery.recordDropped(raw)
        }
        let answer = RuleAnswer.of(link, following: rules.current(in: places.settings), in: places)
        link.rule = answer.match
        route(link, to: answer.target)
    }

    @MainActor private func route(_ link: Link, to target: LinkTarget) {
        if waiting.join(link, to: target) { return }
        if places.settings.switcherSeconds > 0, offersAChoice(target) {
            waiting.add(link, to: target)
            return openNextSwitcher()
        }
        if waiting.isChoosing {
            let destination = delivery.destinationWithoutWaiting(for: target)
            return waiting.add(DirectLink(link: link, destination: destination))
        }
        inBackground { self.delivery.deliver(link, to: target) }
    }

    private func offersAChoice(_ target: LinkTarget) -> Bool {
        switch target {
        case .usual: return Set(system.runningBraves().map(\.copy.appPath)).count > 1
        case .only(let copies): return copies.count > 1
        }
    }

    @MainActor private func openNextSwitcher() {
        guard let target = waiting.startChoosing() else { return }
        inBackground {
            let fallback = self.delivery.fallback(for: target)
            DispatchQueue.main.async { self.openSwitcher(for: target, fallback) }
        }
    }

    @MainActor private func openSwitcher(for target: LinkTarget, _ fallback: Fallback?) {
        let seconds = places.settings.switcherSeconds
        guard let fallback, seconds > 0, offersAChoice(target) else {
            let (links, direct) = waiting.finishChoosing()
            return openNextSwitcher(after: direct) { for link in links { self.delivery.deliver(link, to: target) } }
        }
        let choices = choices(for: target, fallback.choice)
        screen.show(choices, fallback: fallback.choice, seconds: seconds,
                    copy: { [weak self] in self?.copyWaitingLinks() ?? false },
                    done: { [weak self] index, picked in
                        self?.closeSwitcher(index.map { choices[$0] }, fallback, picked)
                    })
    }

    @MainActor private func copyWaitingLinks() -> Bool {
        let links = waiting.linksBeingChosen
        guard links.count > linksOnClipboard else { return true }
        guard clipboard.write(links.map(\.text).joined(separator: "\n")) else { return false }
        linksOnClipboard = links.count
        return true
    }

    private func choices(for target: LinkTarget, _ fallback: SwitcherChoice) -> [SwitcherChoice] {
        let running = system.runningBraves().map { SwitcherChoice(copy: $0.copy, pid: $0.pid) }
        switch target {
        case .usual:
            return SwitcherChoices.list(installed: BraveCopy.installed(in: places), running: running,
                                        fallback: fallback)
        case .only(let copies):
            return SwitcherChoices.only(copies, running: running, fallback: fallback)
        }
    }

    @MainActor private func closeSwitcher(_ chosen: SwitcherChoice?, _ fallback: Fallback, _ picked: String) {
        let wasCopied = picked != "copy" || copyWaitingLinks()
        linksOnClipboard = 0
        let closed = waiting.finishChoosing()
        var links = closed.links
        if picked == "coffee", let coffee = Link(Router.coffeeAddress) { links.append(coffee) }
        if let outcome = Router.outcomesThatOpenNothing[picked] {
            for link in links {
                delivery.record(link, copy: "-", found: "-", way: "none",
                                outcome: wasCopied ? outcome : Router.outcomeOfARefusedCopy, picked: picked)
            }
            return openNextSwitcher(after: closed.direct) {}
        }
        let target = chosen ?? fallback.choice
        let how = chosen == nil ? fallback.found : "switcher"
        openNextSwitcher(after: closed.direct) { self.delivery.deliver(links, to: target, found: how, picked: picked) }
    }

    private func openNextSwitcher(after direct: [DirectLink], handingOverFirst handOver: @escaping () -> Void) {
        inBackground {
            handOver()
            for link in direct { self.delivery.deliver(link) }
            DispatchQueue.main.async { self.openNextSwitcher() }
        }
    }
}
