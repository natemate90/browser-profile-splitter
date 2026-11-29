import Foundation

struct RouterInstall {
    let mac: Mac
    private let files = FileManager.default

    private var locations: Locations { mac.locations }

    func install(_ program: URL) throws -> RouterTurnedOn {
        guard Files.isFile(program) else {
            throw Problem("the LinkRouter program was not found at \(program.path).")
        }
        let app = locations.routerApp
        try RouterApp.requireRouterOrNothing(at: app)
        let staging = locations.routerStagingFolder(madeByProcess: ProcessInfo.processInfo.processIdentifier)
        defer { try? files.removeItem(at: staging) }
        let staged = try signedApp(holding: program, in: staging)
        guard mac.routerProcesses.quit(app, waitingWith: mac.pause) else {
            throw Problem("the router is still running and did not quit. Quit it in Activity Monitor, then try again.")
        }
        let old = try swap(staged, intoPlaceOf: app, keepingTheOldIn: staging)
        try requireValidSignatureOrPutBack(old, inPlaceOf: app)
        try makeSettingsFolder()
        return RouterTurnedOn(app: app, settingsFolder: locations.router,
                              lastClick: RouterPlaces(locations: locations).lastClick, isRegistered: register(app))
    }

    private func signedApp(holding program: URL, in staging: URL) throws -> URL {
        let staged = staging.appendingPathComponent(RouterApp.fileName, isDirectory: true)
        let folders = [staged, RouterApp.contents(of: staged), RouterApp.programFolder(in: staged),
                       RouterApp.resources(in: staged)]
        try? files.removeItem(at: staging)
        try Files.makeFolder(staging)
        try folders.forEach { try Files.makeFolder($0, permissions: RouterApp.folderPermissions) }
        try files.copyItem(at: program, to: RouterApp.program(in: staged))
        try Files.setPermissions(RouterApp.programPermissions, of: RouterApp.program(in: staged))
        let list = try PropertyListSerialization.data(fromPropertyList: RouterApp.facts, format: .xml, options: 0)
        try Files.replace(InfoPlist.file(ofApp: staged), with: list, permissions: RouterApp.filePermissions)
        try Files.replace(RouterApp.sourceDigest(in: staged), with: Data(try FileDigest.sha256(of: program).utf8),
                          permissions: RouterApp.filePermissions)
        try sign(staged)
        try requireValidSignature(of: staged, or: "the built app failed its signature check.")
        return staged
    }

    private func sign(_ app: URL) throws {
        let result = try mac.tools.run(RouterApp.codesign, ["--force", "--sign", "-", app.path])
        guard result.exitStatus == 0 else {
            throw Problem("the router could not be signed. codesign said: \(PrintableText.cleaned(result.output))")
        }
    }

    private func requireValidSignature(of app: URL, or complaint: String) throws {
        do {
            try mac.verifier.verify(app, meeting: RouterApp.adHocSignature)
        } catch {
            throw Problem("\(complaint) \(error.localizedDescription)")
        }
    }

    private func swap(_ staged: URL, intoPlaceOf app: URL, keepingTheOldIn staging: URL) throws -> URL? {
        let retired = staging.appendingPathComponent("previous.app", isDirectory: true)
        let hadApp = Files.existsEvenAsLink(app)
        try Files.makeFolder(locations.launchers)
        if hadApp { try files.moveItem(at: app, to: retired) }
        do {
            try files.moveItem(at: staged, to: app)
        } catch {
            if hadApp { try? files.moveItem(at: retired, to: app) }
            throw error
        }
        return hadApp ? retired : nil
    }

    private func requireValidSignatureOrPutBack(_ old: URL?, inPlaceOf app: URL) throws {
        do {
            try requireValidSignature(of: app, or: "the installed app failed its signature check.")
        } catch {
            try? files.removeItem(at: app)
            guard let old else {
                throw Problem("\(error.localizedDescription) It was removed again.")
            }
            let isBack = (try? files.moveItem(at: old, to: app)) != nil
            throw Problem(error.localizedDescription
                + (isBack ? " The router that was there before was put back." : " The router is gone now."))
        }
    }

    private func makeSettingsFolder() throws {
        try Files.makeFolder(locations.router)
        guard Files.isOwnFolderNotLink(locations.router) else { return }
        try Files.setPermissions(Permissions.folder, of: locations.router)
    }

    private func register(_ app: URL) -> Bool {
        (try? mac.tools.run(RouterApp.launchServicesRegister, ["-f", app.path]))?.exitStatus == 0
    }
}
