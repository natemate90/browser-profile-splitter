import Foundation

public enum UpdaterKind: Equatable {
    case psplit
    case bashScript
}

public enum UpdateResult: Equatable {
    case succeeded
    case failed
    case couldNotReachBrave
}

public enum DailyCheckState: Equatable {
    case off
    case on
    case loadedWithoutItsProgram
    case installedButNotLoaded
}

public struct UpdatesState: Equatable {
    public let jobIsLoaded: Bool
    public let installedUpdater: UpdaterKind?
    public let lastCheck: Date?
    public let lastResult: UpdateResult?
    public let lastMessage: String
    public let lastSuccess: Date?
    public let latestVersion: String?
    public let masterVersion: String?
    public let installedProgramsThatDiffer: [URL]
    public let launchersThatDiffer: [URL]

    public var dailyCheck: DailyCheckState {
        switch (jobIsLoaded, installedUpdater != nil) {
        case (true, true): return .on
        case (false, false): return .off
        case (true, false): return .loadedWithoutItsProgram
        case (false, true): return .installedButNotLoaded
        }
    }

    public var installedPartsThatDiffer: [URL] { installedProgramsThatDiffer + launchersThatDiffer }
    public var installedPartsAreCurrent: Bool { installedPartsThatDiffer.isEmpty }
}

public struct UpdatesTurnedOn: Equatable {
    public let programs: [URL]
    public let launchers: RenewedLaunchers
    public let jobFile: URL
    public let statusFile: URL
    public let replacedTheBashUpdater: Bool
    public let bashUpdaterLeftBehind: URL?
}

public struct UpdatesTurnedOff: Equatable {
    public let jobWasLoaded: Bool
    public let notRemoved: [URL]
    public let keptMaster: URL
    public let keptLog: URL
}
