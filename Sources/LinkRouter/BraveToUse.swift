import Foundation
import SplitterCore

enum BraveToUse {
    static func amongRunning(_ braves: [LiveBrave], frontmost: (Set<pid_t>) -> pid_t?,
                             lastUsed: () -> String?) -> (brave: LiveBrave, found: String)? {
        guard let first = braves.first else { return nil }
        if braves.count == 1 { return (first, "only-one-running") }
        let pids = Set(braves.map(\.pid))
        if let front = frontmost(pids), let match = braves.first(where: { $0.pid == front }) {
            return (match, "lsappinfo")
        }
        if let saved = lastUsed(), let match = braves.first(where: { $0.appPath == saved }) {
            return (match, "saved-file")
        }
        return (first, "first-running")
    }

    static func whenNoneRuns(in places: RouterPlaces) -> (copy: BraveCopy, found: String)? {
        if let saved = SmallTextFile.firstLine(of: places.lastUsed), let copy = BraveCopy.usable(saved, in: places) {
            return (copy, "saved-file")
        }
        if let profile = places.settings.defaultProfile, let copy = BraveCopy.named(profile, in: places) {
            return (copy, "default-copy-file")
        }
        if let copy = BraveCopy.usable(places.installedBrave.path, in: places) {
            return (copy, "plain-brave")
        }
        return nil
    }
}
