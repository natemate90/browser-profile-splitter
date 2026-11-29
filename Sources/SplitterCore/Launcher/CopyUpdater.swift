import Foundation

struct CopyUpdater {
    enum Outcome {
        case replaced
        case failed
        case anotherUpdateRuns
    }

    let locations: Locations
    let bundleCheck: BraveBundleCheck
    let icons: IconApplier
    let log: LogFile
    private let files = FileManager.default

    func replaceCopy(of profile: ProfileName, withFirstUsableOf sources: [CopySource], at time: Date) -> Outcome {
        guard let lock = ProfileCopyLock.take(at: locations.profileCopyLock, now: time) else { return .anotherUpdateRuns }
        defer { lock.release() }
        removeLeftoverIncomingCopies(of: profile)
        let usable = sources.first { replaceCopy(of: profile, with: $0, at: time) }
        return usable == nil ? .failed : .replaced
    }

    private func replaceCopy(of profile: ProfileName, with source: CopySource, at time: Date) -> Bool {
        let name = "\"\(profile.text)\""
        let current = Version.ofApp(at: locations.appCopy(of: profile))?.description ?? "an unknown version"
        log.record("Updating \(name) from \(current) to \(source.version), taken from \(source.app.path).")
        do {
            try replaceCopy(of: profile, withVerifiedCopyOf: source.app, at: time)
            log.record("Update of \(name) finished.")
            return true
        } catch {
            log.record("Update of \(name) from \(source.app.path) failed: \(error.localizedDescription)")
            return false
        }
    }

    private func replaceCopy(of profile: ProfileName, withVerifiedCopyOf source: URL, at time: Date) throws {
        try bundleCheck.requireGenuineBrave(at: source)
        let fresh = locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        do {
            try files.createDirectory(at: locations.appCopies, withIntermediateDirectories: true)
            try files.copyItem(at: source, to: fresh)
            try bundleCheck.requireGenuineBrave(at: fresh)
            try refuseDowngrade(of: profile, to: fresh)
            applyStoredIcon(of: profile, to: fresh)
            try swap(fresh, intoPlaceOf: profile, at: time)
        } catch {
            try? files.removeItem(at: fresh)
            throw error
        }
    }

    private func removeLeftoverIncomingCopies(of profile: ProfileName) {
        let names = (try? files.contentsOfDirectory(atPath: locations.appCopies.path)) ?? []
        for name in names where isIncomingCopy(name, of: profile) {
            let leftover = locations.appCopies.appendingPathComponent(name)
            do {
                try files.removeItem(at: leftover)
            } catch {
                log.record("Could not remove the leftover \(leftover.path): \(error.localizedDescription)")
            }
        }
    }

    private func isIncomingCopy(_ name: String, of profile: ProfileName) -> Bool {
        let prefix = locations.incomingCopyPrefix(of: profile)
        guard name.hasPrefix(prefix), name.hasSuffix(".app") else { return false }
        let processID = name.dropFirst(prefix.count).dropLast(".app".count)
        return !processID.isEmpty && processID.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }

    private func refuseDowngrade(of profile: ProfileName, to fresh: URL) throws {
        guard let current = Version.ofApp(at: locations.appCopy(of: profile)) else { return }
        guard let offered = Version.ofApp(at: fresh), offered >= current else {
            throw Problem("the fresh copy is older than version \(current).")
        }
    }

    private func applyStoredIcon(of profile: ProfileName, to fresh: URL) {
        let picture = locations.icon(of: profile)
        guard Files.isFile(picture) else { return }
        do {
            try icons.apply(picture, to: fresh)
        } catch {
            log.record("Could not set the custom icon on \"\(profile.text)\": \(error.localizedDescription)")
        }
    }

    private func swap(_ fresh: URL, intoPlaceOf profile: ProfileName, at time: Date) throws {
        let current = locations.appCopy(of: profile)
        let retired = locations.retiredCopy(of: profile, at: time)
        try files.createDirectory(at: locations.retiredCopies, withIntermediateDirectories: true)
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
