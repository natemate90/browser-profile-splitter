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
        try Files.replace(sourceDigest, with: Data(FileDigest.sha256(of: launcher).utf8),
                          permissions: LauncherApp.filePermissions)
        try Files.replace(program, with: launcher, permissions: LauncherApp.programPermissions)
        try signing.sign(app, called: "the launcher")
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
