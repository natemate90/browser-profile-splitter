import Foundation

struct DailyJob {
    let mac: Mac
    private let files = FileManager.default

    private var locations: Locations { mac.locations }
    private var service: DailyJobService { mac.dailyJobService }

    var pieces: [URL] {
        [
            locations.updateAgent, locations.bashUpdater, locations.updateStatus, locations.updateAgentErrors,
            locations.updateRunLock, locations.updateBusySince, locations.reopenMessageOfBashUpdater,
            locations.notices, locations.updateWork, locations.programs,
        ]
    }

    var piecesPresent: [URL] { pieces.filter(Files.existsEvenAsLink) }

    func turnOn(installing shipped: ShippedPrograms) throws -> UpdatesTurnedOn {
        try mac.ownFolders.require()
        try requireOwnBaseFolder()
        let hadBashUpdater = Files.existsEvenAsLink(locations.bashUpdater)
        let programs = InstalledPrograms(locations: locations)
        try programs.install(shipped, at: mac.now())
        let launchers = try LauncherRenewal(locations: locations).renew(with: locations.installedLauncher)
        let jobFile = DailyJobFile(locations: locations)
        try jobFile.write(running: locations.installedPsplit)
        service.unload(waitingWith: mac.pause)
        try service.load(jobFile.file)
        try? files.removeItem(at: locations.bashUpdater)
        let scriptIsGone = !Files.existsEvenAsLink(locations.bashUpdater)
        return UpdatesTurnedOn(programs: programs.places, launchers: launchers, jobFile: jobFile.file,
                               statusFile: locations.updateStatus,
                               replacedTheBashUpdater: hadBashUpdater && scriptIsGone,
                               bashUpdaterLeftBehind: scriptIsGone ? nil : locations.bashUpdater)
    }

    func turnOff(keepingTheLastCheck: Bool = true) throws -> UpdatesTurnedOff {
        if Files.existsEvenAsLink(locations.base) { try requireOwnBaseFolder() }
        let lock = try lockThatNoUpdateHolds()
        defer { lock?.release() }
        let wasLoaded = service.unload(waitingWith: mac.pause)
        let removed = pieces.filter { !keepingTheLastCheck || $0 != locations.updateStatus }
        removed.forEach { try? files.removeItem(at: $0) }
        return UpdatesTurnedOff(jobWasLoaded: wasLoaded, notRemoved: removed.filter(Files.existsEvenAsLink),
                                keptMaster: locations.master, keptLog: locations.updateLog)
    }

    private func lockThatNoUpdateHolds() throws -> UpdaterRunLock? {
        guard Files.isFolder(locations.base), !Files.isLink(locations.updateRunLock) else { return nil }
        guard let lock = try UpdaterRunLock.take(at: locations.updateRunLock) else {
            throw StoppedBy(reason: .updateIsRunning)
        }
        return lock
    }

    private func requireOwnBaseFolder() throws {
        try Files.makeFolder(locations.base)
        guard Files.isOwnFolderNotLink(locations.base) else {
            throw Problem("\(locations.base.path) is a link or is not yours.")
        }
    }
}
