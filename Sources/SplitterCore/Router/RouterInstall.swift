import Foundation

struct RouterInstall {
    let locations: Locations
    let tools: ToolRunner
    let verifier: SignatureVerifier
    let processes: RouterProcesses
    let pause: (TimeInterval) -> Void
    private let files = FileManager.default

    func install(_ program: URL) throws -> RouterTurnedOn {
        guard Files.isFile(program) else {
            throw Problem("the LinkRouter program was not found at \(program.path).")
        }
        let app = locations.routerApp
        try RouterApp.requireRouterOrNothing(at: app)
        let staging = locations.routerStagingFolder(madeByProcess: ProcessInfo.processInfo.processIdentifier)
        defer { try? files.removeItem(at: staging) }
        let staged = try signedApp(holding: program, in: staging)
        guard processes.quit(app, waitingWith: pause) else {
            throw Problem("the router is still running. Quit it in Activity Monitor and run this again.")
        }
        try swap(staged, intoPlaceOf: app, keepingTheOldIn: staging)
        try requireValidSignature(of: app, or: "the installed app failed its signature check.")
        try makeSettingsFolder()
        return RouterTurnedOn(app: app, settingsFolder: locations.router,
                              lastClick: RouterPlaces(locations: locations).lastClick, isRegistered: register(app))
    }

    private func signedApp(holding program: URL, in staging: URL) throws -> URL {
        let staged = staging.appendingPathComponent(RouterApp.fileName, isDirectory: true)
        let contents = staged.appendingPathComponent("Contents", isDirectory: true)
        let programFolder = contents.appendingPathComponent("MacOS", isDirectory: true)
        try? files.removeItem(at: staging)
        try files.createDirectory(at: programFolder, withIntermediateDirectories: true)
        try [staged, contents, programFolder].forEach { try setPermissions(RouterApp.folderPermissions, of: $0) }
        try files.copyItem(at: program, to: RouterApp.program(in: staged))
        try setPermissions(RouterApp.programPermissions, of: RouterApp.program(in: staged))
        let list = try PropertyListSerialization.data(fromPropertyList: RouterApp.facts, format: .xml, options: 0)
        try Files.replace(InfoPlist.file(ofApp: staged), with: list, permissions: RouterApp.filePermissions)
        try sign(staged)
        try requireValidSignature(of: staged, or: "the built app failed its signature check.")
        return staged
    }

    private func setPermissions(_ permissions: Int, of place: URL) throws {
        try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: place.path)
    }

    private func sign(_ app: URL) throws {
        let result = try tools.run(RouterApp.codesign, ["--force", "--sign", "-", app.path])
        guard result.exitStatus == 0 else {
            throw Problem("the router could not be signed. codesign said: \(PrintableText.cleaned(result.output))")
        }
    }

    private func requireValidSignature(of app: URL, or complaint: String) throws {
        do {
            try verifier.verify(app, meeting: RouterApp.adHocSignature)
        } catch {
            throw Problem("\(complaint) \(error.localizedDescription)")
        }
    }

    private func swap(_ staged: URL, intoPlaceOf app: URL, keepingTheOldIn staging: URL) throws {
        let retired = staging.appendingPathComponent("previous.app", isDirectory: true)
        let hadApp = Files.existsEvenAsLink(app)
        try files.createDirectory(at: locations.launchers, withIntermediateDirectories: true)
        if hadApp { try files.moveItem(at: app, to: retired) }
        do {
            try files.moveItem(at: staged, to: app)
        } catch {
            if hadApp { try? files.moveItem(at: retired, to: app) }
            throw error
        }
    }

    private func makeSettingsFolder() throws {
        try files.createDirectory(at: locations.router, withIntermediateDirectories: true)
        guard Files.isOwnFolderNotLink(locations.router) else { return }
        try setPermissions(SmallTextFile.folderPermissions, of: locations.router)
    }

    private func register(_ app: URL) -> Bool {
        (try? tools.run(RouterApp.launchServicesRegister, ["-f", app.path]))?.exitStatus == 0
    }
}
