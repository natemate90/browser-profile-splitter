import Foundation

public struct Updates {
    public static let dailyRunTime = String(format: "%02d:%02d", DailyJobFile.hour, DailyJobFile.minute)

    let mac: Mac
    let output: Output

    public init(messages: @escaping MessageSink = { _ in }) {
        self.init(mac: .real, output: Output(sendingTo: messages))
    }

    init(mac: Mac, output: Output = .silent) {
        self.mac = mac
        self.output = output
    }

    public func state(comparedWith shipped: ShippedPrograms? = nil) throws -> UpdatesState {
        try mac.ordinaryUser.require()
        let status = UpdateStatus.read(from: locations.updateStatus)
        return UpdatesState(jobIsLoaded: mac.dailyJobService.isLoaded,
                            installedUpdater: DailyJobProgram.found(in: locations).flatMap { $0.canRun ? $0.kind : nil },
                            lastCheck: date(status.lastCheck), lastResult: status.result.map(result),
                            lastMessage: status.message, lastSuccess: date(status.lastSuccess),
                            latestVersion: status.latestVersion.isEmpty ? nil : status.latestVersion,
                            masterVersion: BraveVersion.ofApp(at: locations.masterApp)?.description,
                            installedProgramsThatDiffer: shipped.map(programsThatDiffer) ?? [],
                            launchersThatDiffer: shipped.map(launchersThatDiffer) ?? [])
    }

    public func turnOn(installing shipped: ShippedPrograms) throws -> UpdatesTurnedOn {
        try mac.ordinaryUser.require()
        return try mac.operationLog.logged("Turning the daily update on") {
            try DailyJob(mac: mac).turnOn(installing: shipped)
        }
    }

    public func turnOff() throws -> UpdatesTurnedOff {
        try mac.ordinaryUser.require()
        return try mac.operationLog.logged("Turning the daily update off") {
            try DailyJob(mac: mac).turnOff()
        }
    }

    public func updateNow(checkOnly: Bool = false, stop: StopRequest = StopRequest()) -> UpdateOutcome {
        let outcome = MasterUpdate(mode: checkOnly ? .checkOnly : .update, mac: mac, output: output, stop: stop).run()
        if !checkOnly, !wasRefused(outcome), hasChromeProfile {
            let log = LogFile(locations.updateLog, startingAfreshAbove: UpdaterMessages.largestLogSize)
            let messages = UpdaterMessages(output: output, log: log, now: mac.now)
            switch mac.googleUpdater.pointAtInstalledChrome() {
            case .pointedAtInstalledChrome(let sentence): messages.say(sentence)
            case .leftAlone(let sentence): messages.warn(sentence)
            }
        }
        return outcome
    }

    private func wasRefused(_ outcome: UpdateOutcome) -> Bool {
        guard case .failed(.refusedToStart) = outcome else { return false }
        return true
    }

    private var locations: Locations { mac.locations }

    private var hasChromeProfile: Bool {
        Files.names(in: locations.appCopies).contains { Browser.chrome.profile(namedBy: $0) != nil }
    }

    private func programsThatDiffer(from shipped: ShippedPrograms) -> [URL] {
        InstalledPrograms(locations: locations).places(differingFrom: shipped)
    }

    private func launchersThatDiffer(from shipped: ShippedPrograms) -> [URL] {
        LauncherRenewal(locations: locations).launchers(differingFrom: shipped.launcher)
    }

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
