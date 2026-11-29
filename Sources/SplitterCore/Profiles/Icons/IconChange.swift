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

    func apply(_ request: IconRequest) throws {
        let profile = request.name
        let program = try installer.requireLauncherProgram()
        let brave = BraveToCopy(locations: locations, bundleCheck: installer.bundleCheck)
        let braveIcon = try brave.icon(of: brave.newestThatPassesItsSignatureCheck())
        let launcher = try launcherOfQuitProfile(profile)
        let colour = try request.colour ?? storedColour(of: profile)
        let logo = try trimmedLogo(of: profile, replacedBy: request.newLogo)
        let label = request.label ?? IconLabel(startOf: profile)
        let picture = try picture(from: braveIcon, colour: colour, label: label, logo: logo)
        let iconFile = try IconFile.bytes(showing: picture)
        if let newLogo = request.newLogo { try storedLogo.store(newLogo, for: profile) }
        try store(picture, colour, for: profile)
        try launcher.replaceIcon(with: iconFile)
        try launcher.replaceProgram(with: program)
        launcher.markAsChanged(at: now())
        output.line("Replacing the app copy with a fresh one that carries the new icon.")
        try copyRefresh.replaceCopy(of: profile, withNewestOf: CopySource.newestFirst(in: locations), at: now())
    }

    private func launcherOfQuitProfile(_ profile: ProfileName) throws -> LauncherApp {
        let launcher = LauncherApp(app: locations.launcher(of: profile))
        guard Files.isFolder(locations.appCopy(of: profile)) else {
            throw Problem("no Brave copy for \"\(profile.text)\". Add the profile first.")
        }
        guard launcher.profile == profile else {
            throw Problem("\"\(launcher.app.path)\" is not a launcher made by the installer. It is left alone.")
        }
        guard !apps.isRunning(locations.appCopy(of: profile)) else {
            throw Problem("quit Brave \(profile.text) first, so its app copy can be replaced.")
        }
        return launcher
    }

    private func storedColour(of profile: ProfileName) throws -> IconColour {
        guard let colour = IconColour.stored(in: locations.colour(of: profile)) else {
            throw Problem("no colour is stored for \"\(profile.text)\" yet, so one must be given.")
        }
        return colour
    }

    private func picture(from braveIcon: URL, colour: IconColour, label: IconLabel, logo: CGImage?) throws -> CGImage {
        guard let original = IconFile.largestPicture(in: braveIcon) else {
            throw Problem("cannot read \(braveIcon.path).")
        }
        return try IconPainter.picture(from: original, colour: colour, label: label, logo: logo)
    }

    private func trimmedLogo(of profile: ProfileName, replacedBy newLogo: Logo?) throws -> CGImage? {
        if newLogo != nil { try storedLogo.requireNone(for: profile) }
        guard let bytes = try newLogo?.png ?? storedLogo.file(of: profile).map({ try Data(contentsOf: $0) }) else {
            return nil
        }
        let file = locations.logo(of: profile)
        output.line("Adding the logo from \(file.path). The label is left out.")
        guard let logo = PNGPicture(bytes) else {
            throw Problem("cannot read the logo picture \(file.path).")
        }
        return try IconPainter.trimmed(logo.image)
    }

    private func store(_ picture: CGImage, _ colour: IconColour, for profile: ProfileName) throws {
        guard let png = PNGPicture(picture).bytes else {
            throw Problem("cannot build the new icon.")
        }
        try FileManager.default.createDirectory(at: locations.icons, withIntermediateDirectories: true)
        try Files.replace(locations.icon(of: profile), with: png, permissions: 0o600)
        try colour.store(in: locations.colour(of: profile))
    }
}
