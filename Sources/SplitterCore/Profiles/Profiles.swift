import Foundation

public struct Profiles {
    let mac: Mac
    let given: Output

    public init(messages: @escaping MessageSink = { _ in }) {
        self.init(mac: .real, output: Output(sendingTo: messages))
    }

    init(mac: Mac, output: Output = .silent) {
        self.mac = mac
        given = output
    }

    public func browser(of name: ProfileName) -> Browser {
        locations.browser(of: name)
    }

    public func launcher(of name: ProfileName, browser: Browser) -> URL {
        locations.launcher(of: name, browser: browser)
    }

    public func dataFolder(of name: ProfileName) -> URL {
        locations.data(of: name)
    }

    public func open(_ name: ProfileName) throws {
        try mac.ordinaryUser.require()
        try mac.apps.bringToFront(locations.launcher(of: name))
    }

    public func quit(_ name: ProfileName) throws {
        try mac.ordinaryUser.require()
        guard mac.apps.quitEveryProcess(startedFrom: locations.appCopy(of: name), waitingWith: mac.pause) else {
            throw Problem("\(browser(of: name).title(of: name)) did not quit. Quit it yourself, then try again.")
        }
    }

    public func browsersToChoose() throws -> [Browser] {
        try mac.ordinaryUser.require()
        let chrome = InstalledChrome(locations: locations, verifier: mac.verifier)
        return chrome.isSignedAsChrome ? [.brave, .chrome] : [.brave]
    }

    public func list() throws -> [ProfileSummary] {
        try mac.ordinaryUser.require()
        return ProfileLister(locations: locations, apps: mac.apps, icons: mac.icons, dock: mac.dock).summaries
    }

    public func requireNoProfile(named name: ProfileName, usingExistingData: Bool = false) throws {
        try mac.ordinaryUser.require()
        try installer.requireNoTrace(of: name, usingExistingData: usingExistingData)
    }

    public func dataKeptWithoutProfile(named name: ProfileName) throws -> URL? {
        try mac.ordinaryUser.require()
        return installer.hasApp(named: name) ? nil : installer.existingData(of: name)
    }

    public func storedLogo(of name: ProfileName) throws -> URL? {
        try storedLogo.file(of: name)
    }

    public func findLogo(_ source: String, stop: StopRequest = StopRequest()) throws -> LogoSearchOutcome {
        try mac.ordinaryUser.require()
        let search = SiteLogoSearch(fetcher: mac.sites(stop), output: output)
        return try LogoSource(home: locations.home, search: search).logo(from: source)
    }

    public func add(_ request: NewProfile, launcher: URL) throws -> AddedProfile {
        try logged("Adding the profile \"\(request.name.text)\"") {
            try ProfileAddition(locations: locations, installer: installer, storedLogo: storedLogo,
                                iconChange: iconChange, apps: mac.apps, log: log).add(request, launcher: launcher)
        }
    }

    public func changeIcon(_ request: IconRequest, launcher: URL) throws {
        try logged("Changing the icon of \"\(request.name.text)\"") {
            try iconChange.apply(request, launcher: launcher)
        }
    }

    public func restoreIcon(_ name: ProfileName) throws {
        try logged("Restoring the icon of \"\(name.text)\"") {
            try setStoredIcon(of: name)
        }
    }

    public func restart(_ name: ProfileName) throws {
        try logged("Restarting \"\(name.text)\"") {
            try quit(name)
            try open(name)
        }
    }

    public func quitBrowserWithoutLauncher(_ name: ProfileName) throws {
        let browser = browser(of: name)
        try logged("Quitting the \(browser.name) that runs from the app copy of \"\(name.text)\" without the launcher") {
            let copy = locations.appCopy(of: name)
            guard mac.apps.quitProcessesWithOtherData(startedFrom: copy, waitingWith: mac.pause) else {
                throw Problem("the \(browser.name) without the launcher did not quit. Look for a question in its window, "
                    + "then try again.")
            }
        }
    }

    public func update(_ name: ProfileName) throws {
        try logged("Updating the app copy of \"\(name.text)\"") {
            let browser = browser(of: name)
            guard Files.isFolderNotLink(locations.appCopy(of: name)) else {
                throw Problem("no \(browser.name) copy for \"\(name.text)\". Add the profile first.")
            }
            guard !mac.apps.isInUse(locations.appCopy(of: name)) else {
                throw Problem("quit \(browser.title(of: name)) first, so its app copy can be replaced.")
            }
            try CopyRefresh(locations: locations, copyUpdater: mac.copyUpdater)
                .replaceCopy(of: name, withNewestOf: CopySource.newestFirst(of: browser, in: locations), at: mac.now())
        }
    }

    public func fixDockIcon(_ name: ProfileName) throws {
        try logged("Fixing the Dock icon of \"\(name.text)\"") {
            try DockIconFix(locations: locations, dock: mac.dock, log: log).pointAtLauncher(name)
        }
    }

    public func renewLaunchers(with launcher: URL) throws -> RenewedLaunchers {
        try logged("Renewing the launchers") {
            try mac.launcherRenewal.renew(with: launcher)
        }
    }

    public func removalPlan(for name: ProfileName, deletingData: Bool) throws -> RemovalPlan {
        try mac.ordinaryUser.require()
        return try ProfileRemovalPlanner(locations: locations, apps: mac.apps).plan(for: name, deletingData: deletingData)
    }

    public func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?) throws -> RemovalResult {
        guard case .profile(let profile, _) = plan.subject else {
            throw Problem("this plan does not remove one profile. Nothing was changed.")
        }
        return try logged("Removing the profile \"\(profile.text)\"") {
            try ProfileRemoval(mac: mac, log: log).remove(plan, of: profile, confirmation: confirmation)
        }
    }

    private var locations: Locations { mac.locations }
    private var log: LogFile { LogFile(locations.launcherLog) }
    private var output: Output { given.alsoRecordingWarnings(in: log) }
    private var storedLogo: StoredLogo { StoredLogo(locations: locations, output: output) }
    private var installer: ProfileInstaller {
        ProfileInstaller(locations: locations, bundleCheck: mac.bundleCheck, signing: mac.adHocSigning, output: output)
    }

    private var iconChange: IconChange {
        IconChange(locations: locations, installer: installer, storedLogo: storedLogo, apps: mac.apps,
                   copyRefresh: CopyRefresh(locations: locations, copyUpdater: mac.copyUpdater), output: output,
                   now: mac.now)
    }

    private func setStoredIcon(of name: ProfileName) throws {
        switch mac.copyUpdater.setStoredIcon(of: name, onlyIfLost: false, at: mac.now()) {
        case .set, .iconIsPresent:
            return
        case .noCopy:
            throw Problem("no \(browser(of: name).name) copy for \"\(name.text)\". Add the profile first.")
        case .noPictureStored:
            throw Problem("no icon is stored for \"\(name.text)\". Change its icon first.")
        case .copyIsInUse:
            throw Problem("quit \(browser(of: name).title(of: name)) first, so its app copy can be replaced.")
        case .anotherUpdateRuns:
            throw Problem("another update is running. Try again in a moment.")
        case .failed:
            throw Problem("the icon of \"\(name.text)\" could not be set. See \(locations.launcherLog.path).")
        }
    }

    private func logged<Outcome>(_ deed: String, _ work: () throws -> Outcome) throws -> Outcome {
        try mac.ordinaryUser.require()
        return try mac.operationLog.logged(deed, work)
    }
}
