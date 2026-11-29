import AppKit

protocol Apps {
    func isRunning(_ app: URL) -> Bool
    func bringToFront(_ app: URL) throws
    func startNewInstance(of app: URL, arguments: [String]) throws
}

struct WorkspaceApps: Apps {
    func isRunning(_ app: URL) -> Bool {
        let place = app.resolvingSymlinksInPath().path
        return NSRunningApplication.runningApplications(withBundleIdentifier: Brave.bundleIdentifier).contains {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == place
        }
    }

    func bringToFront(_ app: URL) throws {
        try open(app, NSWorkspace.OpenConfiguration())
    }

    func startNewInstance(of app: URL, arguments: [String]) throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = arguments
        try open(app, configuration)
    }

    private func open(_ app: URL, _ configuration: NSWorkspace.OpenConfiguration) throws {
        let finished = DispatchSemaphore(value: 0)
        var failure: Error?
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            failure = error
            finished.signal()
        }
        finished.wait()
        if let failure { throw failure }
    }
}
