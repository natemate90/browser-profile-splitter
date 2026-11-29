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

    func turnOff() throws -> UpdatesTurnedOff {
        if Files.existsEvenAsLink(locations.base) { try requireOwnBaseFolder() }
        let wasLoaded = service.unload(waitingWith: mac.pause)
        pieces.forEach { try? files.removeItem(at: $0) }
        return UpdatesTurnedOff(jobWasLoaded: wasLoaded, notRemoved: piecesPresent, keptMaster: locations.master,
                                keptLog: locations.updateLog)
    }

    private func requireOwnBaseFolder() throws {
        try Files.makeFolder(locations.base)
        guard Files.isOwnFolderNotLink(locations.base) else {
            throw Problem("\(locations.base.path) is a link or is not yours.")
        }
    }
}
