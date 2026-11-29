import Foundation

struct OutdatedRunningProfiles {
    let locations: Locations
    let apps: Apps

    func names(runningOlderThan master: BraveVersion) -> [String] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: locations.appCopies.path)) ?? []
        return entries.sorted().compactMap(ProfileName.init(appFileName:))
            .filter { isRunning($0, olderThan: master) }.map(\.text)
    }

    private func isRunning(_ profile: ProfileName, olderThan master: BraveVersion) -> Bool {
        let copy = locations.appCopy(of: profile)
        guard let version = BraveVersion.ofApp(at: copy), version.number < master.number else { return false }
        return apps.isRunning(copy)
    }
}
