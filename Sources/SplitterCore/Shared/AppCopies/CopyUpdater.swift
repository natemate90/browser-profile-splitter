import Foundation

struct CopyUpdater {
    enum Outcome {
        case replaced
        case failed
        case anotherUpdateRuns
    }

    enum IconOutcome {
        case set
        case noCopy
        case noPictureStored
        case iconIsPresent
        case copyIsInUse
        case failed
        case anotherUpdateRuns
    }

    let locations: Locations
    let bundleCheck: BrowserBundleCheck
    let icons: IconApplier
    let apps: Apps
    let googleUpdater: GoogleUpdater
    let log: LogFile
    private let files = FileManager.default

    func replaceCopy(of profile: ProfileName, withFirstUsableOf sources: [CopySource], at time: Date) -> Outcome {
        guard let lock = ProfileCopyLock.take(at: locations.profileCopyLock, now: time) else { return .anotherUpdateRuns }
        defer { lock.release() }
        removeLeftoverIncomingCopies(of: profile)
        let browser = locations.browser(of: profile)
        let usable = sources.first { replaceCopy(of: profile, browser, with: $0, at: time) }
        guard usable != nil else { return .failed }
        if browser == .chrome { log.record(googleUpdater.pointAtInstalledChrome().sentence) }
        return .replaced
    }

    func setStoredIcon(of profile: ProfileName, onlyIfLost: Bool, at time: Date) -> IconOutcome {
        let copy = locations.appCopy(of: profile)
        guard Files.isFolderNotLink(copy) else { return .noCopy }
        guard hasStoredIcon(profile) else { return .noPictureStored }
        if onlyIfLost && icons.hasIcon(copy) { return .iconIsPresent }
        guard !apps.isInUse(copy) else { return .copyIsInUse }
        guard let lock = ProfileCopyLock.take(at: locations.profileCopyLock, now: time) else { return .anotherUpdateRuns }
        defer { lock.release() }
        removeLeftoverIncomingCopies(of: profile)
        let browser = locations.browser(of: profile)
        let fresh = locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        do {
            try makeCopy(of: copy, at: fresh, carryingTheStoredIconOf: profile, browser)
            guard !apps.isInUse(copy) else {
                try files.removeItem(at: fresh)
                log.record("\"\(profile.text)\" was started while its icon was being set again. Its app copy is left as it is.")
                return .copyIsInUse
            }
            try swap(fresh, intoPlaceOf: profile, browser, at: time)
            log.record("Replaced the app copy of \"\(profile.text)\" with a copy of itself that carries the stored icon.")
            return .set
        } catch {
            try? files.removeItem(at: fresh)
            log.record("Could not set the stored icon on \"\(profile.text)\" again: \(error.localizedDescription)")
            return .failed
        }
    }

    private func makeCopy(of copy: URL, at fresh: URL, carryingTheStoredIconOf profile: ProfileName,
                          _ browser: Browser) throws {
        try files.copyItem(at: copy, to: fresh)
        try icons.remove(from: fresh)
        try bundleCheck.requireGenuine(browser, at: fresh)
        try icons.apply(locations.icon(of: profile), to: fresh)
    }

    private func replaceCopy(of profile: ProfileName, _ browser: Browser, with source: CopySource, at time: Date) -> Bool {
        let name = "\"\(profile.text)\""
        let current = Version.ofApp(at: locations.appCopy(of: profile, browser: browser))?.description
            ?? "an unknown version"
        log.record("Updating \(name) from \(current) to \(source.version), taken from \(source.app.path).")
        do {
            try replaceCopy(of: profile, browser, withVerifiedCopyOf: source.app, at: time)
            log.record("Update of \(name) finished.")
            return true
        } catch {
            log.record("Update of \(name) from \(source.app.path) failed: \(error.localizedDescription)")
            return false
        }
    }

    private func replaceCopy(of profile: ProfileName, _ browser: Browser, withVerifiedCopyOf source: URL,
                             at time: Date) throws {
        try bundleCheck.requireGenuine(browser, at: source)
        let fresh = locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        do {
            try Files.makeFolder(locations.appCopies)
            try files.copyItem(at: source, to: fresh)
            try bundleCheck.requireGenuine(browser, at: fresh)
            try refuseDowngrade(of: locations.appCopy(of: profile, browser: browser), to: fresh)
            if hasStoredIcon(profile) { _ = applyStoredIcon(of: profile, to: fresh) }
            guard !apps.isInUse(locations.appCopy(of: profile, browser: browser)) else {
                throw Problem("the profile was started meanwhile.")
            }
            try swap(fresh, intoPlaceOf: profile, browser, at: time)
        } catch {
            try? files.removeItem(at: fresh)
            throw error
        }
    }

    private func removeLeftoverIncomingCopies(of profile: ProfileName) {
        let names = (try? files.contentsOfDirectory(atPath: locations.appCopies.path)) ?? []
        for name in names where locations.isIncomingCopy(name, of: profile) {
            let leftover = locations.appCopies.appendingPathComponent(name)
            do {
                try files.removeItem(at: leftover)
            } catch {
                log.record("Could not remove the leftover \(leftover.path): \(error.localizedDescription)")
            }
        }
    }

    private func refuseDowngrade(of copy: URL, to fresh: URL) throws {
        guard let current = Version.ofApp(at: copy) else { return }
        guard let offered = Version.ofApp(at: fresh), offered >= current else {
            throw Problem("the fresh copy is older than version \(current).")
        }
    }

    private func hasStoredIcon(_ profile: ProfileName) -> Bool {
        Files.isFile(locations.icon(of: profile))
    }

    private func applyStoredIcon(of profile: ProfileName, to app: URL) -> Bool {
        do {
            try icons.apply(locations.icon(of: profile), to: app)
            return true
        } catch {
            log.record("Could not set the custom icon on \"\(profile.text)\": \(error.localizedDescription)")
            return false
        }
    }

    private func swap(_ fresh: URL, intoPlaceOf profile: ProfileName, _ browser: Browser, at time: Date) throws {
        let current = locations.appCopy(of: profile, browser: browser)
        let retired = locations.retiredCopy(of: profile, browser: browser, at: time)
        try Files.makeFolder(locations.retiredCopies)
        try files.moveItem(at: current, to: retired)
        do {
            try files.moveItem(at: fresh, to: current)
        } catch {
            putBack(retired, to: current)
            throw error
        }
        removeRetired(retired)
    }

    private func putBack(_ retired: URL, to current: URL) {
        do {
            try files.moveItem(at: retired, to: current)
        } catch {
            log.record("Could not put the old copy back. It is at \(retired.path): \(error.localizedDescription)")
        }
    }

    private func removeRetired(_ retired: URL) {
        do {
            try files.removeItem(at: retired)
        } catch {
            log.record("Could not remove \(retired.path). You can delete it by hand.")
        }
    }
}
