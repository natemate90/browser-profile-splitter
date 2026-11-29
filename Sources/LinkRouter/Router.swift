import AppKit
import SplitterCore

final class Router: @unchecked Sendable {
    static let coffeeAddress = "https://buymeacoffee.com/natemate90"

    private let places: RouterPlaces
    private let log: ClickLog
    private let tracker: Tracker
    private let work = DispatchQueue(label: "local.brave-profiles.link-router.work",
                                     qos: .userInitiated, attributes: .concurrent)
    @MainActor private var waiting: [Link] = []
    @MainActor private var choosing = false
    @MainActor private var panel: SwitcherPanel?
    @MainActor private var lastOtherApp: NSRunningApplication?
    @MainActor private var appBeforePanel: NSRunningApplication?

    init(places: RouterPlaces) {
        self.places = places
        log = ClickLog(places: places)
        tracker = Tracker(places: places)
    }

    @MainActor func noteActivation(_ app: NSRunningApplication) {
        if app.processIdentifier != getpid() { lastOtherApp = app }
        if let brave = RunningBrave.check(app, in: places) { tracker.note(brave.live) }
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

    @MainActor func accept(_ raw: String) {
        guard let link = Link(raw) else {
            log.record(link: Link.schemeOnly(raw) + ":", copy: "-", found: "-", way: "none",
                       outcome: "dropped-not-http-https-or-file", picked: "none")
            return
        }
        if choosing {
            waiting.append(link)
            return
        }
        let seconds = places.settings.switcherSeconds
        if seconds > 0, runningPaths(runningBraves()).count > 1 {
            choosing = true
            waiting = [link]
            work.async {
                let (running, found) = self.findRunning()
                DispatchQueue.main.async { self.openSwitcher(running, found, seconds) }
            }
            return
        }
        work.async { self.deliver(link) }
    }

    @MainActor private func runningBraves() -> [RunningBrave] {
        NSWorkspace.shared.runningApplications.compactMap { RunningBrave.check($0, in: places) }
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
        let live = runningBraves()
        guard let running, runningPaths(live).count > 1 else {
            let links = takeWaiting()
            work.async { for link in links { self.deliver(link) } }
            return
        }
        let fallback = SwitcherChoice(copy: running.copy, pid: running.app.processIdentifier)
        let everyRunning = live.map { SwitcherChoice(copy: $0.copy, pid: $0.app.processIdentifier) }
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
                log.record(link: link.summary, copy: "-", found: "-", way: "none",
                           outcome: "cancelled", picked: picked)
            }
            giveFocusBack()
            return
        }
        appBeforePanel = nil
        let target = chosen ?? fallback
        let how = chosen == nil ? found : "switcher"
        work.async { self.deliverChosen(links, target, how, picked) }
    }

    private func deliverChosen(_ links: [Link], _ target: SwitcherChoice, _ found: String,
                               _ picked: String) {
        if let running = liveInstance(target) {
            for link in links { hand(link, to: running, found: found, picked: picked) }
            return
        }
        let problem = start(target.copy, links)
        for link in links {
            log.record(link: link.summary, copy: target.copy.label, found: found, way: "start",
                       outcome: problem.map { "failed-" + $0 } ?? "started", picked: picked)
        }
    }

    private func liveInstance(_ target: SwitcherChoice) -> RunningBrave? {
        if let pid = target.pid,
           let live = RunningBrave.check(pid: pid, path: target.copy.appPath, in: places) { return live }
        let apps = DispatchQueue.main.sync { NSWorkspace.shared.runningApplications }
        return apps.compactMap { RunningBrave.check($0, in: places) }
            .first { $0.copy.appPath == target.copy.appPath }
    }

    private func deliver(_ link: Link) {
        let (running, found) = findRunning()
        guard let running else {
            startStopped(link)
            return
        }
        hand(link, to: running, found: found, picked: "none")
    }

    private func hand(_ link: Link, to running: RunningBrave, found: String, picked: String) {
        var note = ""
        var answer = BraveEvents.automationAnswer(ask: false)
        if answer == OSStatus(errAEEventWouldRequireUserConsent) {
            answer = BraveEvents.automationAnswer(ask: true)
            note = "asked-"
        }
        if answer == noErr {
            switch BraveEvents.sendGetURL(link.text, to: running.app.processIdentifier) {
            case .sent:
                let front = bringForward(running.app)
                log.record(link: link.summary, copy: running.copy.label, found: found, way: "1",
                           outcome: note + "sent-front-" + (front ? "yes" : "no"), picked: picked)
                return
            case .noAnswer:
                let front = bringForward(running.app)
                log.record(link: link.summary, copy: running.copy.label, found: found, way: "1",
                           outcome: note + "sent-no-answer-in-3s-front-" + (front ? "yes" : "no"),
                           picked: picked)
                return
            case .failed(let code):
                note += "way1-error-\(code)-"
            }
        } else {
            note += "way1-not-allowed-\(answer)-"
        }
        let problem = start(running.copy, [link])
        let front = bringForward(running.app)
        let result = problem.map { "failed-" + $0 } ?? "started-front-" + (front ? "yes" : "no")
        log.record(link: link.summary, copy: running.copy.label, found: found, way: "2",
                   outcome: note + result, picked: picked)
    }

    private func findRunning() -> (RunningBrave?, String) {
        let recorded = tracker.newestLive { RunningBrave.check(pid: $0.pid, path: $0.appPath, in: places) }
        if let recorded { return (recorded, "record") }
        let apps = DispatchQueue.main.sync { NSWorkspace.shared.runningApplications }
        let braves = apps.compactMap { RunningBrave.check($0, in: places) }
        let choice = BraveToUse.amongRunning(braves.map(\.live), frontmost: FrontmostBrave.process) {
            SmallTextFile.firstLine(of: places.lastUsed)
        }
        guard let choice else { return (nil, "none-running") }
        return (braves.first { $0.app.processIdentifier == choice.brave.pid }, choice.found)
    }

    private func startStopped(_ link: Link) {
        guard let (copy, found) = BraveToUse.whenNoneRuns(in: places) else {
            log.record(link: link.summary, copy: "-", found: "none", way: "none",
                       outcome: "failed-no-brave-found", picked: "none")
            return
        }
        let problem = start(copy, [link])
        log.record(link: link.summary, copy: copy.label, found: found, way: "start",
                   outcome: problem.map { "failed-" + $0 } ?? "started", picked: "none")
    }

    private func start(_ copy: BraveCopy, _ links: [Link]) -> String? {
        let setup = NSWorkspace.OpenConfiguration()
        setup.createsNewApplicationInstance = true
        setup.allowsRunningApplicationSubstitution = false
        setup.activates = true
        setup.addsToRecentItems = false
        var arguments: [String] = []
        if let data = copy.dataPath { arguments.append("--user-data-dir=" + data) }
        arguments.append("--")
        arguments.append(contentsOf: links.map(\.text))
        setup.arguments = arguments
        let box = ProblemBox()
        let done = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: copy.appPath, isDirectory: true),
                                           configuration: setup) { _, error in
            if let error { box.text = "open-error-\((error as NSError).code)" }
            done.signal()
        }
        if done.wait(timeout: .now() + 15) == .timedOut { return "open-no-answer-in-15s" }
        return box.text
    }

    private func bringForward(_ app: NSRunningApplication) -> Bool {
        DispatchQueue.main.sync {
            NSApp.yieldActivation(to: app)
            return app.activate()
        }
    }
}

final class ProblemBox {
    var text: String?
}
