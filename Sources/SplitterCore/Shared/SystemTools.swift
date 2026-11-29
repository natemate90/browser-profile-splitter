import Foundation

struct SystemTools {
    let locations: Locations
    let userID: uid_t
    let tools: ToolRunner
    let apps: Apps
    let verifier: SignatureVerifier
    let webLinkOpeners: WebLinkOpeners
    let routerProcesses: RouterProcesses
    let now: () -> Date
    let pause: (TimeInterval) -> Void

    static var onThisMac: SystemTools {
        SystemTools(locations: .ofCurrentUser, userID: getuid(), tools: ProcessToolRunner(), apps: WorkspaceApps(),
                    verifier: CodeSignatureVerifier(), webLinkOpeners: WorkspaceWebLinkOpeners(),
                    routerProcesses: SignalledRouterProcesses(), now: Date.init, pause: { Thread.sleep(forTimeInterval: $0) })
    }

    var ordinaryUser: OrdinaryUser { OrdinaryUser(userID: userID, home: locations.home) }
    var defaultBrowser: DefaultBrowser { DefaultBrowser(locations: locations, openers: webLinkOpeners) }
    var deedLog: DeedLog { DeedLog(log: LogFile(locations.launcherLog), now: now) }
    var updaterAgent: UpdaterAgent { UpdaterAgent(tools: tools, userID: userID) }
}
