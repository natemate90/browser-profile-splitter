import Foundation

struct ProfileAddition {
    let locations: Locations
    let installer: ProfileInstaller
    let storedLogo: StoredLogo
    let iconChange: IconChange
    let apps: Apps
    let log: LogFile

    func add(_ request: NewProfile, launcher: URL) throws -> AddedProfile {
        let profile = request.name
        let label = request.label ?? IconLabel(startOf: profile)
        try storedLogo.requireFolderThatIsNoLink()
        try installer.requireNoTrace(of: profile, usingExistingData: request.usesExistingData)
        if request.newLogo != nil { try storedLogo.requireNone(for: profile) }
        _ = try storedLogo.file(of: profile)
        try installer.install(profile, browser: request.browser, usingExistingData: request.usesExistingData,
                              launcher: launcher)
        let icon = IconRequest(name: profile, colour: request.colour, label: label,
                               logo: request.newLogo.map(LogoChange.replace) ?? .keep)
        return AddedProfile(name: profile, browser: request.browser, launcher: locations.launcher(of: profile),
                            dataFolder: locations.data(of: profile), label: label,
                            reasonTheIconWasNotMade: reasonTheIconWasNotMade(for: icon, launcher), wasOpened: open(profile))
    }

    private func reasonTheIconWasNotMade(for request: IconRequest, _ launcher: URL) -> String? {
        do {
            try iconChange.apply(request, launcher: launcher)
            return nil
        } catch {
            log.record("The icon of \"\(request.name.text)\" could not be made: \(error.localizedDescription)")
            return error.localizedDescription
        }
    }

    private func open(_ profile: ProfileName) -> Bool {
        do {
            try apps.bringToFront(locations.launcher(of: profile))
            return true
        } catch {
            log.record("The launcher of \"\(profile.text)\" could not be opened: \(error.localizedDescription)")
            return false
        }
    }
}
