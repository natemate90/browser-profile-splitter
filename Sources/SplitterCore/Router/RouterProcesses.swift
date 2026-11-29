import AppKit

protocol RouterProcesses {
    func isRunning(_ router: URL) -> Bool
    func quit(_ router: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool
}

struct SignalledRouterProcesses: RouterProcesses {
    static let checksUntilGone = 10
    static let secondsBetweenChecks: TimeInterval = 0.5

    func isRunning(_ router: URL) -> Bool {
        !processes(of: router).isEmpty
    }

    func quit(_ router: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        let processes = processes(of: router)
        processes.forEach { kill($0, SIGTERM) }
        var checks = 0
        while processes.contains(where: isAlive), checks < SignalledRouterProcesses.checksUntilGone {
            pause(SignalledRouterProcesses.secondsBetweenChecks)
            checks += 1
        }
        return !processes.contains(where: isAlive)
    }

    private func processes(of router: URL) -> [pid_t] {
        let place = router.resolvingSymlinksInPath().path
        return NSRunningApplication.runningApplications(withBundleIdentifier: RouterApp.bundleIdentifier)
            .filter { !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == place }
            .map(\.processIdentifier)
    }

    private func isAlive(_ process: pid_t) -> Bool {
        kill(process, 0) == 0
    }
}
