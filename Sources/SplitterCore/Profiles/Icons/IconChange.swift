import CoreGraphics
import Foundation

struct IconChange {
    let locations: Locations
    let installer: ProfileInstaller
    let storedLogo: StoredLogo
    let apps: Apps
    let copyRefresh: CopyRefresh
    let output: Output
    let now: () -> Date

    func apply(_ request: IconRequest, launcher launcherProgram: URL) throws {
        let profile = request.name
        let browser = locations.browser(of: profile)
        let program = try installer.launcherProgram(at: launcherProgram)
        let toCopy = BrowserToCopy(browser: browser, locations: locations, bundleCheck: installer.bundleCheck)
        let browserIcon = try toCopy.icon(of: toCopy.newestThatPassesItsSignatureCheck())
        let launcher = try launcherOfQuitProfile(profile, browser)
        let sources = CopySource.newestFirst(of: browser, in: locations)
        _ = try copyRefresh.sourcesNotOlderThanTheCopy(of: profile, among: sources)
        let colour = try request.colour ?? storedColour(of: profile)
        let label = request.label ?? IconLabel.stored(in: locations.label(of: profile)) ?? IconLabel(startOf: profile)
        let logo = try trimmedLogo(of: profile, after: request.logo)
        let picture = try picture(from: browserIcon, colour: colour, label: label, logo: logo)
        let iconFile = try IconFile.bytes(showing: picture)
        try storedLogo.apply(request.logo, for: profile)
        try store(picture, colour, label, for: profile)
        try launcher.replaceIcon(with: iconFile)
        try launcher.replaceProgram(with: program, signing: installer.signing)
        launcher.markAsChanged(at: now())
        output.line("Replacing the app copy with a fresh one that carries the new icon.")
        try copyRefresh.replaceCopy(of: profile, withNewestOf: sources, at: now())
    }

    private func launcherOfQuitProfile(_ profile: ProfileName, _ browser: Browser) throws -> LauncherApp {
        let launcher = LauncherApp(app: locations.launcher(of: profile, browser: browser))
        let copy = locations.appCopy(of: profile, browser: browser)
        guard Files.isFolder(copy) else {
            throw Problem("no \(browser.name) copy for \"\(profile.text)\". Add the profile first.")
        }
        guard launcher.profile == profile else {
            throw Problem("\"\(launcher.app.path)\" is not a launcher made by the installer. It is left alone.")
        }
        guard !apps.isInUse(copy) else {
            throw Problem("quit \(browser.title(of: profile)) first, so its app copy can be replaced.")
        }
        return launcher
    }

    private func storedColour(of profile: ProfileName) throws -> IconColour {
        guard let colour = IconColour.stored(in: locations.colour(of: profile)) else {
            throw Problem("no colour is stored for \"\(profile.text)\" yet, so one must be given.")
        }
        return colour
    }

    private func picture(from browserIcon: URL, colour: IconColour, label: IconLabel, logo: CGImage?) throws -> CGImage {
        guard let original = IconFile.largestPicture(in: browserIcon) else {
            throw Problem("cannot read \(browserIcon.path).")
        }
        return try IconPainter.picture(from: original, colour: colour, label: label, logo: logo)
    }

    private func logoBytes(of profile: ProfileName, after change: LogoChange) throws -> Data? {
        switch change {
        case .keep: return try storedLogo.file(of: profile).map { try Data(contentsOf: $0) }
        case .replace(let logo): return logo.png
        case .remove: return nil
        }
    }

    private func trimmedLogo(of profile: ProfileName, after change: LogoChange) throws -> CGImage? {
        guard let bytes = try logoBytes(of: profile, after: change) else { return nil }
        let file = locations.logo(of: profile)
        output.line("Adding the logo from \(file.path). The label is left out.")
        guard let logo = PNGPicture(bytes) else {
            throw Problem("cannot read the logo picture \(file.path).")
        }
        return try IconPainter.trimmed(logo.image)
    }

    private func store(_ picture: CGImage, _ colour: IconColour, _ label: IconLabel, for profile: ProfileName) throws {
        guard let png = PNGPicture(picture).bytes else {
            throw Problem("cannot build the new icon.")
        }
        try Files.makeFolder(locations.icons)
        try Files.replace(locations.icon(of: profile), with: png)
        try colour.store(in: locations.colour(of: profile))
        try label.store(in: locations.label(of: profile))
    }
}
