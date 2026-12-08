import Foundation
import SplitterCore

struct Fallback {
    let choice: SwitcherChoice
    let found: String
}

struct LinkDelivery {
    let places: RouterPlaces
    let system: BraveSystem
    let log: ClickLog
    let tracker: Tracker

    func deliver(_ link: Link, to target: LinkTarget) {
        switch target {
        case .usual:
            deliverAsUsual(link)
        case .only(let copies):
            let fallback = lastUsed(among: copies)
            deliver([link], to: fallback.choice, found: fallback.found, picked: "none")
        }
    }

    func deliver(_ links: [Link], to target: SwitcherChoice, found: String, picked: String) {
        if let running = liveInstance(of: target) {
            for link in links { hand(link, to: running, found: found, picked: picked) }
            return
        }
        let problem = start(target.copy, links)
        for link in links {
            record(link, copy: target.copy.label, found: found, way: "start",
                   outcome: problem.map { "failed-" + $0 } ?? "started", picked: picked)
        }
    }

    func deliver(_ direct: DirectLink) {
        guard let destination = direct.destination else {
            return recordNoBraveFound(direct.link)
        }
        deliver([direct.link], to: destination.choice, found: destination.found, picked: "none")
    }

    func destinationWithoutWaiting(for target: LinkTarget) -> Fallback? {
        if let fallback = fallback(for: target, asksForFrontmost: false) { return fallback }
        guard let (copy, found) = BraveToUse.whenNoneRuns(in: places) else { return nil }
        return Fallback(choice: SwitcherChoice(copy: copy, pid: nil), found: found)
    }

    func fallback(for target: LinkTarget, asksForFrontmost: Bool = true) -> Fallback? {
        switch target {
        case .usual:
            let (running, found) = findRunning(asksForFrontmost: asksForFrontmost)
            return running.map { Fallback(choice: SwitcherChoice(copy: $0.copy, pid: $0.pid), found: found) }
        case .only(let copies):
            return lastUsed(among: copies)
        }
    }

    func record(_ link: Link, copy: String, found: String, way: String, outcome: String, picked: String) {
        log.record(Click(link: link.summary, copy: copy, found: found, way: way, outcome: outcome, picked: picked,
                         rule: link.rule))
    }

    func recordDropped(_ raw: String) {
        log.record(Click(link: Link.schemeOnly(raw) + ":", copy: "-", found: "-", way: "none",
                         outcome: "dropped-not-http-https-or-file", picked: "none", rule: .none))
    }

    private func recordNoBraveFound(_ link: Link) {
        record(link, copy: "-", found: "none", way: "none", outcome: "failed-no-brave-found", picked: "none")
    }

    private func deliverAsUsual(_ link: Link) {
        let (running, found) = findRunning()
        guard let running else {
            return startStopped(link)
        }
        hand(link, to: running, found: found, picked: "none")
    }

    private func lastUsed(among copies: [BraveCopy]) -> Fallback {
        let recorded = tracker.newest { brave in copies.first { $0.appPath == brave.appPath } }
        let (copy, found) = BraveToUse.amongRule(copies, recorded: recorded) {
            SmallTextFile.firstLine(of: places.lastUsed)
        }
        return Fallback(choice: SwitcherChoice(copy: copy, pid: nil), found: found)
    }

    private func findRunning(asksForFrontmost: Bool = true) -> (RunningBrave?, String) {
        if let recorded = tracker.newest(system.stillRuns) { return (recorded, "record") }
        let braves = system.runningBraves()
        let frontmost = { (wanted: Set<pid_t>) in asksForFrontmost ? system.frontmost(among: wanted) : nil }
        let choice = BraveToUse.amongRunning(braves.map(\.live), frontmost: frontmost) {
            SmallTextFile.firstLine(of: places.lastUsed)
        }
        guard let choice else { return (nil, "none-running") }
        return (braves.first { $0.pid == choice.brave.pid }, choice.found)
    }

    private func liveInstance(of target: SwitcherChoice) -> RunningBrave? {
        if let pid = target.pid,
           let live = system.stillRuns(LiveBrave(pid: pid, appPath: target.copy.appPath)) { return live }
        return system.runningBraves().first { $0.copy.appPath == target.copy.appPath }
    }

    private func hand(_ link: Link, to running: RunningBrave, found: String, picked: String) {
        let permission = permissionToSendEvents()
        let handover = handover(of: link, to: running, allowedWith: permission.status)
        record(link, copy: running.copy.label, found: found, way: handover.way,
               outcome: handover.outcome(afterAsking: permission.wasAsked), picked: picked)
    }

    private func permissionToSendEvents() -> (status: OSStatus, wasAsked: Bool) {
        let silent = system.permissionToSendEvents(asking: false)
        guard silent == OSStatus(errAEEventWouldRequireUserConsent) else { return (silent, false) }
        return (system.permissionToSendEvents(asking: true), true)
    }

    private func handover(of link: Link, to running: RunningBrave, allowedWith status: OSStatus) -> Handover {
        guard status == noErr else {
            return startInstead(link, in: running, because: .eventsNotAllowed(status: status))
        }
        switch system.sendGetURL(link.text, to: running.pid) {
        case .sent: return .sent(front: system.bringForward(running.pid))
        case .noAnswer: return .sentWithoutAnswer(front: system.bringForward(running.pid))
        case .failed(let code): return startInstead(link, in: running, because: .eventFailed(code: code))
        }
    }

    private func startInstead(_ link: Link, in running: RunningBrave,
                              because reason: Handover.ReasonToStartInstead) -> Handover {
        let problem = start(running.copy, [link])
        return .startedInstead(reason, problem: problem, front: system.bringForward(running.pid))
    }

    private func startStopped(_ link: Link) {
        guard let (copy, found) = BraveToUse.whenNoneRuns(in: places) else {
            return recordNoBraveFound(link)
        }
        let problem = start(copy, [link])
        record(link, copy: copy.label, found: found, way: "start",
               outcome: problem.map { "failed-" + $0 } ?? "started", picked: "none")
    }

    private func start(_ copy: BraveCopy, _ links: [Link]) -> String? {
        let profile = copy.dataPath.map { ["--user-data-dir=" + $0] + Browser.brave.extraStartArguments } ?? []
        return system.start(URL(fileURLWithPath: copy.appPath, isDirectory: true),
                            arguments: profile + ["--"] + links.map(\.text))
    }
}
