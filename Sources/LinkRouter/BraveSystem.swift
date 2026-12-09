import AppKit
import SplitterCore

protocol BraveSystem {
    func runningBraves() -> [RunningBrave]
    func stillRuns(_ brave: LiveBrave) -> RunningBrave?
    func frontmost(among wanted: Set<pid_t>) -> pid_t?
    func permissionToSendEvents(asking: Bool) -> OSStatus
    func sendGetURL(_ text: String, to pid: pid_t) -> SendResult
    func start(_ app: URL, arguments: [String]) -> String?
    func bringForward(_ pid: pid_t) -> Bool
}

struct MacBraveSystem: BraveSystem {
    static let secondsToWaitForAStart: TimeInterval = 15

    let places: RouterPlaces
    var processArguments: ProcessArguments = SysctlProcessArguments()

    func running(_ app: NSRunningApplication) -> RunningBrave? {
        guard !app.isTerminated,
              let id = app.bundleIdentifier,
              id.caseInsensitiveCompare(Brave.bundleIdentifier) == .orderedSame,
              let path = app.bundleURL?.path else { return nil }
        return running(app.processIdentifier, from: path)
    }

    func running(_ pid: pid_t, from path: String) -> RunningBrave? {
        guard let copy = BraveCopy.usable(path, in: places), runsOwnData(copy, pid) else { return nil }
        return RunningBrave(pid: pid, copy: copy)
    }

    private func runsOwnData(_ copy: BraveCopy, _ pid: pid_t) -> Bool {
        guard let data = copy.dataPath else { return true }
        return processArguments.runs(pid, withDataFolder: data)
    }

    func runningBraves() -> [RunningBrave] {
        onMain { NSWorkspace.shared.runningApplications }.compactMap(running)
    }

    func stillRuns(_ brave: LiveBrave) -> RunningBrave? {
        guard let app = NSRunningApplication(processIdentifier: brave.pid),
              let found = running(app),
              found.copy.appPath == brave.appPath else { return nil }
        return found
    }

    func frontmost(among wanted: Set<pid_t>) -> pid_t? {
        FrontmostBrave().process(among: wanted)
    }

    func permissionToSendEvents(asking: Bool) -> OSStatus {
        BraveEvents.automationAnswer(ask: asking)
    }

    func sendGetURL(_ text: String, to pid: pid_t) -> SendResult {
        BraveEvents.sendGetURL(text, to: pid)
    }

    func start(_ app: URL, arguments: [String]) -> String? {
        do {
            try NewAppInstance().start(app, arguments: arguments,
                                       secondsToWait: MacBraveSystem.secondsToWaitForAStart)
            return nil
        } catch is AppGaveNoAnswer {
            return "open-no-answer-in-15s"
        } catch {
            return "open-error-\((error as NSError).code)"
        }
    }

    func bringForward(_ pid: pid_t) -> Bool {
        onMain {
            guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
            NSApp.yieldActivation(to: app)
            return app.activate()
        }
    }

    private func onMain<Answer>(_ ask: () -> Answer) -> Answer {
        Thread.isMainThread ? ask() : DispatchQueue.main.sync(execute: ask)
    }
}
