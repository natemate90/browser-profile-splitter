import AppKit

protocol Apps {
    func isRunning(_ app: URL) -> Bool
    func hasOtherProcesses(startedFrom app: URL) -> Bool
    func isSeenToRunWithOtherData(_ app: URL) -> Bool
    func bringToFront(_ app: URL) throws
    func startNewInstance(of app: URL, arguments: [String]) throws
    func quitEveryProcess(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool
    func quitProcessesWithOtherData(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool
    func isAlive(_ process: pid_t) -> Bool
}

extension Apps {
    func isInUse(_ app: URL) -> Bool {
        isRunning(app) || hasOtherProcesses(startedFrom: app)
    }
}

public struct AppGaveNoAnswer: LocalizedError {
    public var errorDescription: String? { "macOS gave no answer in time." }
}

public struct NewAppInstance {
    public init() {}

    public func start(_ app: URL, arguments: [String], secondsToWait: TimeInterval? = nil) throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.allowsRunningApplicationSubstitution = false
        configuration.activates = true
        configuration.addsToRecentItems = false
        configuration.arguments = arguments
        try WorkspaceApps.open(app, configuration, secondsToWait: secondsToWait)
    }
}

struct WorkspaceApps: Apps {
    static let checksUntilQuit = 20
    static let secondsBetweenChecks: TimeInterval = 0.5

    let locations: Locations
    var processArguments: ProcessArguments = SysctlProcessArguments()

    func isRunning(_ app: URL) -> Bool {
        !instances(of: app).isEmpty
    }

    func hasOtherProcesses(startedFrom app: URL) -> Bool {
        processesStarted(from: app).count > instances(of: app).count
    }

    func isSeenToRunWithOtherData(_ app: URL) -> Bool {
        !processesSeenWithOtherData(startedFrom: app).isEmpty
    }

    func quitEveryProcess(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        quit(processesStarted(from: app), waitingWith: pause)
    }

    func quitProcessesWithOtherData(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        quit(processesSeenWithOtherData(startedFrom: app), waitingWith: pause)
    }

    private func quit(_ started: [NSRunningApplication], waitingWith pause: (TimeInterval) -> Void) -> Bool {
        let processes = started.map(\.processIdentifier)
        started.forEach { $0.terminate() }
        var checks = 0
        while processes.contains(where: isAlive), checks < WorkspaceApps.checksUntilQuit {
            pause(WorkspaceApps.secondsBetweenChecks)
            checks += 1
        }
        return !processes.contains(where: isAlive)
    }

    private func instances(of app: URL) -> [NSRunningApplication] {
        let started = processesStarted(from: app)
        let own = processArguments.instances(among: started.map(\.processIdentifier),
                                             withDataFolder: locations.data(ofAppCopy: app)?.path)
        return started.filter { own.contains($0.processIdentifier) }
    }

    private func processesSeenWithOtherData(startedFrom app: URL) -> [NSRunningApplication] {
        guard let folder = locations.data(ofAppCopy: app)?.path else { return [] }
        return processesStarted(from: app)
            .filter { processArguments.isSeenToRun($0.processIdentifier, withOtherDataThan: folder) }
    }

    private func processesStarted(from app: URL) -> [NSRunningApplication] {
        let place = app.resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated && isAlive($0.processIdentifier) && $0.bundleURL?.resolvingSymlinksInPath().path == place
        }
    }

    func isAlive(_ process: pid_t) -> Bool {
        kill(process, 0) == 0
    }

    func bringToFront(_ app: URL) throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = false
        try WorkspaceApps.open(app, configuration, secondsToWait: nil)
    }

    func startNewInstance(of app: URL, arguments: [String]) throws {
        try NewAppInstance().start(app, arguments: arguments)
    }

    static func open(_ app: URL, _ configuration: NSWorkspace.OpenConfiguration, secondsToWait: TimeInterval?) throws {
        let finished = DispatchSemaphore(value: 0)
        let answer = Answer()
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            answer.failure = error
            finished.signal()
        }
        if let secondsToWait {
            guard finished.wait(timeout: .now() + secondsToWait) == .success else { throw AppGaveNoAnswer() }
        } else {
            finished.wait()
        }
        if let failure = answer.failure { throw failure }
    }

    private final class Answer {
        var failure: Error?
    }
}
