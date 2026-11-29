import Foundation

struct InstalledUpdater {
    let program: URL
    let kind: UpdaterKind

    static func found(in locations: Locations) -> InstalledUpdater? {
        let known = [
            InstalledUpdater(program: locations.installedPsplit, kind: .psplit),
            InstalledUpdater(program: locations.bashUpdater, kind: .bashScript),
        ]
        return known.first(where: \.canRun) ?? known.first { Files.isFile($0.program) }
    }

    var canRun: Bool {
        Files.isFile(program) && FileManager.default.isExecutableFile(atPath: program.path)
    }
}
