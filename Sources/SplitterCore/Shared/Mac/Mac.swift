import Foundation

struct Mac {
    var locations: Locations
    var userID: uid_t
    var verifier: SignatureVerifier
    var icons: IconApplier
    var apps: Apps
    var dock: Dock
    var tools: ToolRunner
    var trash: TrashCan
    var webLinkOpeners: WebLinkOpeners
    var routerProcesses: RouterProcesses
    var fetcher: (StopRequest) -> Fetcher
    var sites: (StopRequest) -> SiteFetcher
    var now: () -> Date
    var wait: (_ seconds: TimeInterval, _ stop: StopRequest?) throws -> Void
    var freeBytes: (URL) -> Int?

    static var real: Mac {
        let locations = Locations.ofCurrentUser
        return Mac(locations: locations, userID: getuid(), verifier: CodeSignatureVerifier(),
                   icons: WorkspaceIconApplier(), apps: WorkspaceApps(locations: locations),
                   dock: MacDock(tools: ProcessToolRunner()), tools: ProcessToolRunner(),
                   trash: SystemTrash(), webLinkOpeners: WorkspaceWebLinkOpeners(),
                   routerProcesses: SignalledRouterProcesses(), fetcher: { HTTPSFetcher(stop: $0) },
                   sites: { HTTPSSiteFetcher(stop: $0) }, now: Date.init, wait: realWait, freeBytes: freeBytesOnVolume)
    }

    var ordinaryUser: OrdinaryUser { OrdinaryUser(userID: userID, home: locations.home) }
    var ownFolders: OwnFolders { OwnFolders(locations: locations) }
    var bundleCheck: BrowserBundleCheck { BrowserBundleCheck(verifier: verifier) }
    var adHocSigning: AdHocSigning { AdHocSigning(tools: tools) }
    var launcherRenewal: LauncherRenewal {
        LauncherRenewal(locations: locations, signing: adHocSigning, verifier: verifier)
    }
    var googleUpdater: GoogleUpdater { GoogleUpdater(locations: locations, verifier: verifier, tools: tools) }
    var copyUpdater: CopyUpdater {
        CopyUpdater(locations: locations, bundleCheck: bundleCheck, icons: icons, apps: apps,
                    googleUpdater: googleUpdater, log: LogFile(locations.launcherLog))
    }
    var defaultBrowser: DefaultBrowser { DefaultBrowser(locations: locations, openers: webLinkOpeners) }
    var operationLog: OperationLog { OperationLog(log: LogFile(locations.launcherLog), now: now) }
    var dailyJobService: DailyJobService { DailyJobService(tools: tools, userID: userID) }

    func pause(_ seconds: TimeInterval) {
        try? wait(seconds, nil)
    }

    private static func realWait(_ seconds: TimeInterval, unlessStoppedBy stop: StopRequest?) throws {
        guard let stop else { return Thread.sleep(forTimeInterval: seconds) }
        try stop.pause(seconds: seconds)
    }

    private static func freeBytesOnVolume(holding folder: URL) -> Int? {
        try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
    }
}
