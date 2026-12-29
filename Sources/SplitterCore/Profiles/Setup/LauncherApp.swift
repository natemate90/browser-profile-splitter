import Foundation

struct LauncherApp {
    static let programName = "launch"
    static let iconName = "app"
    static let folderPermissions = 0o755
    static let programPermissions = 0o755
    static let filePermissions = 0o644

    let app: URL

    var contents: URL { app.appendingPathComponent("Contents", isDirectory: true) }
    var programFolder: URL { contents.appendingPathComponent("MacOS", isDirectory: true) }
    var resources: URL { contents.appendingPathComponent("Resources", isDirectory: true) }
    var program: URL { programFolder.appendingPathComponent(LauncherApp.programName) }
    var nameFile: URL { resources.appendingPathComponent("profile-name") }
    var icon: URL { resources.appendingPathComponent(LauncherApp.iconName + ".icns") }
    var sourceDigest: URL { resources.appendingPathComponent("built-from-sha256") }
    var facts: URL { InfoPlist.file(ofApp: app) }

    static func facts(about profile: ProfileName, _ browser: Browser) -> [String: Any] {
        [
            "CFBundleName": browser.title(of: profile),
            "CFBundleIdentifier": LauncherIdentifier.of(profile),
            "CFBundleExecutable": programName,
            "CFBundleIconFile": iconName,
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "LSUIElement": true,
        ]
    }

    var identifier: String? { InfoPlist.text("CFBundleIdentifier", ofApp: app) }
    var hasOwnProgramFolder: Bool { Files.isOwnFolderNotLink(programFolder) }

    var profile: ProfileName? {
        guard [app, contents, resources].allSatisfy(Files.isOwnFolderNotLink),
              [facts, nameFile].allSatisfy(Files.isFileNotLink),
              let name = ProfileName.written(in: nameFile),
              identifier == LauncherIdentifier.of(name) else { return nil }
        return name
    }

    func isSigned(accordingTo verifier: SignatureVerifier) -> Bool {
        guard let identifier else { return false }
        let ownSignature = SigningRequirement(text: "identifier \"\(identifier)\"", isCheckedStrictly: false)
        return (try? verifier.verify(app, meeting: ownSignature)) != nil
    }

    func create(for profile: ProfileName, _ browser: Browser, program launcher: Data, icon browserIcon: Data,
                signing: AdHocSigning) throws {
        try makeFolder(app)
        do {
            try [contents, programFolder, resources].forEach(makeFolder)
            let list = try PropertyListSerialization.data(fromPropertyList: LauncherApp.facts(about: profile, browser),
                                                          format: .xml, options: 0)
            try Files.replace(facts, with: list, permissions: LauncherApp.filePermissions)
            try Files.replace(nameFile, with: Data(profile.text.utf8), permissions: LauncherApp.filePermissions)
            try replaceIcon(with: browserIcon)
            try replaceProgram(with: launcher, signing: signing)
        } catch {
            try? FileManager.default.removeItem(at: app)
            throw error
        }
    }

    func replaceProgram(with launcher: Data, signing: AdHocSigning) throws {
        let earlier = (program: contents(of: program), digest: contents(of: sourceDigest))
        do {
            try write(program: launcher, digest: Data(FileDigest.sha256(of: launcher).utf8))
            try signing.sign(app, called: "the launcher")
            guard isSigned(accordingTo: signing.verifier) else {
                throw Problem("the launcher failed its signature check.")
            }
        } catch {
            try? write(program: earlier.program, digest: earlier.digest)
            throw error
        }
    }

    private func write(program newProgram: Data?, digest: Data?) throws {
        try write(digest, to: sourceDigest, permissions: LauncherApp.filePermissions)
        try write(newProgram, to: program, permissions: LauncherApp.programPermissions)
    }

    private func write(_ bytes: Data?, to file: URL, permissions: Int) throws {
        if let bytes {
            try Files.replace(file, with: bytes, permissions: permissions)
        } else if Files.existsEvenAsLink(file) {
            try FileManager.default.removeItem(at: file)
        }
    }

    private func contents(of file: URL) -> Data? {
        Files.isFileNotLink(file) ? FileManager.default.contents(atPath: file.path) : nil
    }

    func replaceIcon(with icon: Data) throws {
        try Files.replace(self.icon, with: icon, permissions: LauncherApp.filePermissions)
    }

    func markAsChanged(at time: Date) {
        try? FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: app.path)
    }

    private func makeFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: LauncherApp.folderPermissions],
                                              ofItemAtPath: folder.path)
    }
}
