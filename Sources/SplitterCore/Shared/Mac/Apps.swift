import AppKit

protocol Apps {
    func isRunning(_ app: URL) -> Bool
    func bringToFront(_ app: URL) throws
    func startNewInstance(of app: URL, arguments: [String]) throws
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
    func isRunning(_ app: URL) -> Bool {
        let place = app.resolvingSymlinksInPath().path
        return NSRunningApplication.runningApplications(withBundleIdentifier: Brave.bundleIdentifier).contains {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == place
        }
    }

    func bringToFront(_ app: URL) throws {
        try WorkspaceApps.open(app, NSWorkspace.OpenConfiguration(), secondsToWait: nil)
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
