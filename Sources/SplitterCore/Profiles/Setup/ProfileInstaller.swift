import Foundation

struct ProfileInstaller {
    let locations: Locations
    let bundleCheck: BrowserBundleCheck
    let signing: AdHocSigning
    let output: Output
    private let files = FileManager.default

    func hasApp(named profile: ProfileName) -> Bool {
        appsNamed(profile).contains(where: Files.existsEvenAsLink)
    }

    func requireNoTrace(of profile: ProfileName, usingExistingData: Bool = false) throws {
        if let part = appsNamed(profile).first(where: Files.existsEvenAsLink) {
            throw Problem("a profile named \"\(profile.text)\" already exists: \(part.path). "
                + "Choose another name, or remove that profile first.")
        }
        if usingExistingData {
            try requireExistingData(of: profile)
        } else if Files.existsEvenAsLink(locations.data(of: profile)) {
            throw Problem("a data folder for \"\(profile.text)\" already exists: \(locations.data(of: profile).path). "
                + "A new profile only uses existing data when that is asked for. Choose another name, or ask for it.")
        }
        if let other = InstalledLaunchers(locations: locations).app(sharingTheIdentifierOf: profile) {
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

    func launcherProgram(at file: URL) throws -> Data {
        guard Files.isFile(file), let program = files.contents(atPath: file.path) else {
            throw Problem("the Launcher program was not found at \(file.path).")
        }
        return program
    }

    func install(_ profile: ProfileName, browser: Browser, usingExistingData: Bool = false,
                 launcher: URL) throws {
        let program = try launcherProgram(at: launcher)
        let toCopy = BrowserToCopy(browser: browser, locations: locations, bundleCheck: bundleCheck)
        let source = try toCopy.newestThatPassesItsSignatureCheck()
        let icon = try Data(contentsOf: toCopy.icon(of: source))
        output.line("Using \(browser.name) \(source.version) from \(source.app.path).")
        try requireNoTrace(of: profile, usingExistingData: usingExistingData)
        var made: [MadePart] = []
        do {
            try makeEveryPart(of: profile, browser, from: source, program: program, icon: icon,
                              usingExistingData: usingExistingData, noting: &made)
        } catch {
            takeBack(made)
            throw Problem("\(error.localizedDescription) Nothing was set up.")
        }
    }

    private func makeEveryPart(of profile: ProfileName, _ browser: Browser, from source: CopySource, program: Data,
                               icon: Data, usingExistingData: Bool, noting made: inout [MadePart]) throws {
        let fresh = locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        let launcher = LauncherApp(app: locations.launcher(of: profile, browser: browser))
        try [locations.appCopies, locations.profileData, locations.launchers].forEach { try Files.makeFolder($0) }
        output.line("Copying the \(browser.name) app. This takes a few seconds.")
        made.append(.app(fresh))
        try copy(browser, from: source.app, to: fresh)
        if usingExistingData {
            try requireExistingData(of: profile)
        } else {
            try makeEmptyDataFolder(of: profile, noting: &made)
        }
        try launcher.create(for: profile, browser, program: program, icon: icon, signing: signing)
        made.append(.app(launcher.app))
        try files.moveItem(at: fresh, to: locations.appCopy(of: profile, browser: browser))
    }

    private func makeEmptyDataFolder(of profile: ProfileName, noting made: inout [MadePart]) throws {
        let data = locations.data(of: profile)
        guard !Files.existsEvenAsLink(data) else {
            throw Problem("the data folder \(data.path) appeared while the profile was set up.")
        }
        try Files.makeFolder(data)
        made.append(.emptyDataFolder(data))
    }

    private func copy(_ browser: Browser, from source: URL, to fresh: URL) throws {
        try? files.removeItem(at: fresh)
        try files.copyItem(at: source, to: fresh)
        do {
            try bundleCheck.requireGenuine(browser, at: fresh)
        } catch {
            throw Problem("the copy of \(browser.name) failed its signature check.")
        }
    }

    private func appsNamed(_ profile: ProfileName) -> [URL] {
        Browser.allCases.flatMap { [locations.launcher(of: profile, browser: $0), locations.appCopy(of: profile, browser: $0)] }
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
}
