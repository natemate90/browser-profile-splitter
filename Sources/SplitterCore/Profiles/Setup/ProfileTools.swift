import Foundation

struct ProfileTools {
    let locations: Locations
    let launcherProgram: URL
    let userID: uid_t
    let verifier: SignatureVerifier
    let icons: IconApplier
    let apps: Apps
    let sites: SiteFetcher
    let output: Output
    let now: () -> Date

    static func onThisMac(launcherProgram: URL, output: Output) -> ProfileTools {
        ProfileTools(locations: .ofCurrentUser, launcherProgram: launcherProgram, userID: getuid(),
                     verifier: CodeSignatureVerifier(), icons: WorkspaceIconApplier(), apps: WorkspaceApps(),
                     sites: HTTPSSiteFetcher(stop: StopRequest()), output: output, now: Date.init)
    }
}
