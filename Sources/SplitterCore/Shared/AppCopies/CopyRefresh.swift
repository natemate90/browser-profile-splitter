import Foundation

struct CopyRefresh {
    let locations: Locations
    let copyUpdater: CopyUpdater

    func replaceCopy(of profile: ProfileName, withNewestOf sources: [CopySource], at time: Date) throws {
        guard !sources.isEmpty else {
            throw Problem("there is no Brave app to copy from. Run brave-profile-update.sh first.")
        }
        let current = Version.ofApp(at: locations.appCopy(of: profile))
        let notOlder = sources.filter { !Version.isNewer(current, than: $0.version) }
        guard !notOlder.isEmpty else {
            throw Problem("every Brave app to copy from is older than the app copy of \"\(profile.text)\".")
        }
        switch copyUpdater.replaceCopy(of: profile, withFirstUsableOf: notOlder, at: time) {
        case .replaced:
            return
        case .anotherUpdateRuns:
            throw Problem("another update is running. Try again in a moment.")
        case .failed:
            throw Problem("the app copy of \"\(profile.text)\" could not be replaced. See \(locations.launcherLog.path).")
        }
    }
}
