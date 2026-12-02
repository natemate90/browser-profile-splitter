import Foundation

struct CopyRefresh {
    let locations: Locations
    let copyUpdater: CopyUpdater

    func replaceCopy(of profile: ProfileName, withNewestOf sources: [CopySource], at time: Date) throws {
        let notOlder = try sourcesNotOlderThanTheCopy(of: profile, among: sources)
        switch copyUpdater.replaceCopy(of: profile, withFirstUsableOf: notOlder, at: time) {
        case .replaced:
            return
        case .anotherUpdateRuns:
            throw Problem("another update is running. Try again in a moment.")
        case .failed:
            throw Problem("the app copy of \"\(profile.text)\" could not be replaced. See \(locations.launcherLog.path).")
        }
    }

    func sourcesNotOlderThanTheCopy(of profile: ProfileName, among sources: [CopySource]) throws -> [CopySource] {
        let browser = locations.browser(of: profile)
        guard !sources.isEmpty else {
            throw Problem("there is no \(browser.name) app to copy from. \(browser.howToGetIt)")
        }
        let current = Version.ofApp(at: locations.appCopy(of: profile))
        let notOlder = sources.filter { !Version.isNewer(current, than: $0.version) }
        guard !notOlder.isEmpty else {
            throw Problem("every \(browser.name) app to copy from is older than the app copy of \"\(profile.text)\".")
        }
        return notOlder
    }
}
