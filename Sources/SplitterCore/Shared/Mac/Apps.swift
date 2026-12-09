import AppKit

protocol Apps {
    func isRunning(_ app: URL) -> Bool
    func isInUse(_ app: URL) -> Bool
    func bringToFront(_ app: URL) throws
    func startNewInstance(of app: URL, arguments: [String]) throws
    func quit(_ app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool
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

    func isInUse(_ app: URL) -> Bool {
        !processesStarted(from: app).isEmpty
    }

    func quit(_ app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        let instances = instances(of: app)
        let processes = instances.map(\.processIdentifier)
        instances.forEach { $0.terminate() }
        var checks = 0
        while processes.contains(where: isAlive), checks < WorkspaceApps.checksUntilQuit {
            pause(WorkspaceApps.secondsBetweenChecks)
            checks += 1
        }
        return !processes.contains(where: isAlive)
    }

    private func instances(of app: URL) -> [NSRunningApplication] {
        let started = processesStarted(from: app)
        guard let data = locations.data(ofAppCopy: app) else { return started }
        return started.filter { processArguments.runs($0.processIdentifier, withDataFolder: data.path) }
    }

    private func processesStarted(from app: URL) -> [NSRunningApplication] {
        let place = app.resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == place
        }
    }

    private func isAlive(_ process: pid_t) -> Bool {
        kill(process, 0) == 0
    }

    func bringToFront(_ app: URL) throws {
        let own = instances(of: app)
        let sharesItsAppWithAnotherProcess = processesStarted(from: app).count > own.count
        if sharesItsAppWithAnotherProcess, own.count == 1, activate(own[0]) { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = false
        try WorkspaceApps.open(app, configuration, secondsToWait: nil)
    }

    private func activate(_ instance: NSRunningApplication) -> Bool {
        NSApp?.yieldActivation(to: instance)
        return instance.activate()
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
