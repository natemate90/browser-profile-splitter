import AppKit
import SplitterCore

struct LiveBrave: Equatable {
    let pid: pid_t
    let appPath: String
}

struct RunningBrave {
    let app: NSRunningApplication
    let copy: BraveCopy

    var live: LiveBrave { LiveBrave(pid: app.processIdentifier, appPath: copy.appPath) }

    static func check(_ app: NSRunningApplication, in places: RouterPlaces) -> RunningBrave? {
        guard !app.isTerminated,
              let id = app.bundleIdentifier,
              id.caseInsensitiveCompare(Brave.bundleIdentifier) == .orderedSame,
              let path = app.bundleURL?.path,
              let copy = BraveCopy.usable(path, in: places) else { return nil }
        return RunningBrave(app: app, copy: copy)
    }

    static func check(pid: pid_t, path: String, in places: RouterPlaces) -> RunningBrave? {
        guard let app = NSRunningApplication(processIdentifier: pid),
              let found = check(app, in: places),
              found.copy.appPath == path else { return nil }
        return found
    }
}
