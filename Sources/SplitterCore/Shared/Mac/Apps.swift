import AppKit

protocol Apps {
    func isRunning(_ app: URL) -> Bool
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

    func isRunning(_ app: URL) -> Bool {
        !instances(of: app).isEmpty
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
        let place = app.resolvingSymlinksInPath().path
        return NSRunningApplication.runningApplications(withBundleIdentifier: Brave.bundleIdentifier).filter {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == place
        }
    }

    private func isAlive(_ process: pid_t) -> Bool {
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
