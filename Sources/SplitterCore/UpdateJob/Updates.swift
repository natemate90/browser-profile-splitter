import Foundation

public struct Updates {
    let tools: SystemTools

    public init() {
        tools = .onThisMac
    }

    init(tools: SystemTools) {
        self.tools = tools
    }

    public func state() throws -> UpdatesState {
        try tools.ordinaryUser.require()
        let status = UpdateStatus.read(from: locations.updateStatus)
        return UpdatesState(jobIsLoaded: tools.updaterAgent.isLoaded,
                            installedUpdater: InstalledUpdater.found(in: locations).flatMap { $0.canRun ? $0.kind : nil },
                            lastCheck: date(status.lastCheck), lastResult: status.result.map(result),
                            lastMessage: status.message, lastSuccess: date(status.lastSuccess),
                            latestVersion: status.latestVersion.isEmpty ? nil : status.latestVersion,
                            masterVersion: BraveVersion.ofApp(at: locations.masterApp)?.description)
    }

    public func turnOn(installing psplit: URL, and launcher: URL) throws -> UpdatesTurnedOn {
        try tools.ordinaryUser.require()
        return try tools.deedLog.logged("Turning the daily update on") {
            try job.turnOn(installing: psplit, and: launcher)
        }
    }

    public func turnOff() throws -> UpdatesTurnedOff {
        try tools.ordinaryUser.require()
        return try tools.deedLog.logged("Turning the daily update off") {
            try job.turnOff()
        }
    }

    private var locations: Locations { tools.locations }
    private var job: UpdateJob { UpdateJob(locations: locations, agent: tools.updaterAgent, pause: tools.pause) }

    private func date(_ seconds: Int) -> Date? {
        seconds > 0 ? Date(timeIntervalSince1970: TimeInterval(seconds)) : nil
    }

    private func result(_ result: UpdateStatus.Result) -> UpdateResult {
        switch result {
        case .ok: return .succeeded
        case .failed: return .failed
        case .network: return .couldNotReachBrave
        }
    }
}
