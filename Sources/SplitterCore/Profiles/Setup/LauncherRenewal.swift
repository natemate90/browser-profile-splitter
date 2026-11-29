import Foundation

public struct RenewedLaunchers: Equatable {
    public let renewed: [URL]
    public let leftAlone: [URL]
}

struct LauncherRenewal {
    let locations: Locations

    func renew(with program: URL) throws -> RenewedLaunchers {
        try OwnFolders(locations: locations).require()
        guard Files.isFile(program), let bytes = FileManager.default.contents(atPath: program.path) else {
            throw Problem("the Launcher program was not found at \(program.path).")
        }
        let installed = InstalledLaunchers(locations: locations)
        let launchers = installed.launchers.filter(\.hasOwnProgramFolder)
        for launcher in launchers {
            try renew(launcher, with: bytes)
        }
        let unsafe = installed.launchers.filter { !$0.hasOwnProgramFolder }.map(\.app)
        return RenewedLaunchers(renewed: launchers.map(\.app), leftAlone: unsafe + installed.strangersNamedLikeLaunchers)
    }

    func launchers(differingFrom program: URL) -> [URL] {
        guard let shipped = try? FileDigest.sha256(of: program) else { return [] }
        return InstalledLaunchers(locations: locations).launchers
            .filter { (try? FileDigest.sha256(of: $0.program)) != shipped }.map(\.app)
    }

    private func renew(_ launcher: LauncherApp, with program: Data) throws {
        do {
            try launcher.replaceProgram(with: program)
        } catch {
            throw Problem("the launcher \(launcher.app.path) could not be renewed: \(error.localizedDescription)")
        }
    }
}
