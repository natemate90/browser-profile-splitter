import Foundation

struct UpdateJob {
    let locations: Locations
    let agent: UpdaterAgent
    let pause: (TimeInterval) -> Void
    private let files = FileManager.default

    func turnOn(installing psplit: URL, and launcher: URL) throws -> UpdatesTurnedOn {
        try requireOwnBaseFolder()
        let hadBashUpdater = Files.existsEvenAsLink(locations.bashUpdater)
        try InstalledPrograms(locations: locations).install(psplit: psplit, launcher: launcher)
        let launchers = try LauncherRenewal(locations: locations).renew(with: locations.installedLauncher)
        let agentFile = UpdateAgentFile(locations: locations)
        try agentFile.write(running: locations.installedPsplit)
        agent.unload(waitingWith: pause)
        try agent.load(agentFile.file)
        try? files.removeItem(at: locations.bashUpdater)
        let scriptIsGone = !Files.existsEvenAsLink(locations.bashUpdater)
        return UpdatesTurnedOn(programs: [locations.installedPsplit, locations.installedLauncher], launchers: launchers,
                               agentFile: agentFile.file, statusFile: locations.updateStatus,
                               replacedTheBashUpdater: hadBashUpdater && scriptIsGone,
                               bashUpdaterLeftBehind: scriptIsGone ? nil : locations.bashUpdater)
    }

    func turnOff() throws -> UpdatesTurnedOff {
        if Files.existsEvenAsLink(locations.base) { try requireOwnBaseFolder() }
        let wasLoaded = agent.unload(waitingWith: pause)
        let pieces = [
            locations.updateAgent, locations.bashUpdater, locations.updateStatus, locations.updateAgentErrors,
            locations.updateRunLock, locations.updateBusySince, locations.reopenMessageOfBashUpdater,
            locations.notices, locations.updateWork, locations.programs,
        ]
        pieces.forEach { try? files.removeItem(at: $0) }
        return UpdatesTurnedOff(jobWasLoaded: wasLoaded, notRemoved: pieces.filter(Files.existsEvenAsLink),
                                keptMaster: locations.master, keptLog: locations.updateLog)
    }

    private func requireOwnBaseFolder() throws {
        try files.createDirectory(at: locations.base, withIntermediateDirectories: true)
        guard Files.isOwnFolderNotLink(locations.base) else {
            throw Problem("\(locations.base.path) is a link or is not yours.")
        }
    }
}
