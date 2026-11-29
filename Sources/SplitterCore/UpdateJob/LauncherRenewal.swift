import Foundation

public struct RenewedLaunchers: Equatable {
    public let renewed: [URL]
    public let leftAlone: [URL]
}

struct LauncherRenewal {
    let locations: Locations

    func renew(with program: URL) throws -> RenewedLaunchers {
        guard Files.isFile(program), let bytes = FileManager.default.contents(atPath: program.path) else {
            throw Problem("the Launcher program was not found at \(program.path).")
        }
        let apps = appsInLaunchers
        let launchers = apps.filter(isLauncherWithOwnProgramFolder)
        for launcher in launchers {
            try renew(launcher, with: bytes)
        }
        let leftAlone = apps.filter { !launchers.contains($0) && isNamedLikeALauncher($0) }
        return RenewedLaunchers(renewed: launchers, leftAlone: leftAlone)
    }

    private func isLauncherWithOwnProgramFolder(_ app: URL) -> Bool {
        let launcher = LauncherApp(app: app)
        return launcher.profile != nil && Files.isOwnFolderNotLink(launcher.programFolder)
    }

    private var appsInLaunchers: [URL] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: locations.launchers.path)) ?? []).sorted()
        return names.filter { $0.hasSuffix(".app") }.map { locations.launchers.appendingPathComponent($0, isDirectory: true) }
    }

    private func isNamedLikeALauncher(_ app: URL) -> Bool {
        let name = app.lastPathComponent
        return name.hasPrefix(Brave.profileAppNameStart) && name != RouterApp.fileName
    }

    private func renew(_ launcher: URL, with program: Data) throws {
        do {
            try LauncherApp(app: launcher).replaceProgram(with: program)
        } catch {
            throw Problem("the launcher \(launcher.path) could not be renewed: \(error.localizedDescription)")
        }
    }
}
