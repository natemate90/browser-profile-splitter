import Foundation

struct ProfileInstaller {
    let locations: Locations
    let bundleCheck: BraveBundleCheck
    let launcherProgram: URL
    let output: Output
    private let files = FileManager.default

    func requireNoTrace(of profile: ProfileName, usingExistingData: Bool = false) throws {
        let apps = [locations.launcher(of: profile), locations.appCopy(of: profile)]
        if let part = apps.first(where: Files.existsEvenAsLink) {
            throw Problem("a profile named \"\(profile.text)\" already exists: \(part.path). "
                + "Choose another name, or remove that profile first.")
        }
        if usingExistingData {
            try requireExistingData(of: profile)
        } else if Files.existsEvenAsLink(locations.data(of: profile)) {
            throw Problem("a data folder for \"\(profile.text)\" already exists: \(locations.data(of: profile).path). "
                + "A new profile only uses existing data when that is asked for. Choose another name, or ask for it.")
        }
        if let other = launcherSharingTheIdentifier(of: profile) {
            throw Problem("the name \"\(profile.text)\" cannot be used beside the launcher \(other.path). "
                + "Both would get the app id \(LauncherIdentifier.of(profile)), "
                + "because a space and a dash are written the same way in it. Choose another name.")
        }
    }

    func existingData(of profile: ProfileName) -> URL? {
        let folder = RemovableItem(profile.text, in: locations.profileData, .folder)
        return folder.isOwnAndNoLink ? folder.place : nil
    }

    func requireExistingData(of profile: ProfileName) throws {
        guard existingData(of: profile) != nil else {
            throw Problem("the data folder of \"\(profile.text)\" is missing, is a link or is not yours: "
                + "\(locations.data(of: profile).path). Nothing was set up.")
        }
    }

    func requireLauncherProgram() throws -> Data {
        guard Files.isFile(launcherProgram), let program = files.contents(atPath: launcherProgram.path) else {
            throw Problem("the Launcher program was not found at \(launcherProgram.path).")
        }
        return program
    }

    func install(_ profile: ProfileName, usingExistingData: Bool = false) throws {
        let program = try requireLauncherProgram()
        let brave = BraveToCopy(locations: locations, bundleCheck: bundleCheck)
        let source = try brave.newestThatPassesItsSignatureCheck()
        let icon = try Data(contentsOf: brave.icon(of: source))
        output.line("Using Brave \(source.version) from \(source.app.path).")
        try requireNoTrace(of: profile, usingExistingData: usingExistingData)
        var made: [MadePart] = []
        do {
            try makeEveryPart(of: profile, from: source, program: program, icon: icon,
                              usingExistingData: usingExistingData, noting: &made)
        } catch {
            takeBack(made)
            throw Problem("\(error.localizedDescription) Nothing was set up.")
        }
    }

    private func makeEveryPart(of profile: ProfileName, from source: CopySource, program: Data, icon: Data,
                               usingExistingData: Bool, noting made: inout [MadePart]) throws {
        let fresh = locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        let launcher = LauncherApp(app: locations.launcher(of: profile))
        try [locations.appCopies, locations.profileData, locations.launchers].forEach(makeFolder)
        output.line("Copying the Brave app. This takes a few seconds.")
        made.append(.app(fresh))
        try copyBrave(from: source.app, to: fresh)
        if usingExistingData {
            try requireExistingData(of: profile)
        } else {
            try makeEmptyDataFolder(of: profile, noting: &made)
        }
        try launcher.create(for: profile, program: program, icon: icon)
        made.append(.app(launcher.app))
        try files.moveItem(at: fresh, to: locations.appCopy(of: profile))
    }

    private func makeEmptyDataFolder(of profile: ProfileName, noting made: inout [MadePart]) throws {
        let data = locations.data(of: profile)
        try files.createDirectory(at: data, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        made.append(.emptyDataFolder(data))
    }

    private func makeFolder(_ folder: URL) throws {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func copyBrave(from source: URL, to fresh: URL) throws {
        try? files.removeItem(at: fresh)
        try files.copyItem(at: source, to: fresh)
        do {
            try bundleCheck.requireGenuineBrave(at: fresh)
        } catch {
            throw Problem("the copy of Brave failed its signature check.")
        }
    }

    func takeBack(_ made: [MadePart]) {
        made.reversed().forEach(takeBack)
    }

    private func takeBack(_ part: MadePart) {
        switch part {
        case .emptyDataFolder(let folder):
            rmdir(folder.path)
        case .app(let app):
            try? files.removeItem(at: app)
        }
        if Files.existsEvenAsLink(part.place) {
            output.warning("Could not remove \(part.place.path). You can delete it by hand.")
        }
    }

    private func launcherSharingTheIdentifier(of profile: ProfileName) -> URL? {
        let names = (try? files.contentsOfDirectory(atPath: locations.launchers.path)) ?? []
        let apps = names.filter { $0.hasSuffix(".app") }.sorted()
            .map { locations.launchers.appendingPathComponent($0, isDirectory: true) }
        return apps.first { LauncherApp(app: $0).identifier == LauncherIdentifier.of(profile) }
    }
}
