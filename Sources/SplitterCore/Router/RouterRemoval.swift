import Foundation

struct RouterRemoval {
    let mac: Mac

    func removeApp() throws -> Bool {
        let app = mac.locations.routerApp
        guard Files.existsEvenAsLink(app) else { return false }
        try RouterApp.requireRouterOrNothing(at: app)
        guard mac.routerProcesses.quit(app, waitingWith: mac.pause) else {
            throw Problem("the router is still running and did not quit. Quit it in Activity Monitor, then try again.")
        }
        _ = try? mac.tools.run(RouterApp.launchServicesRegister, ["-u", app.path])
        try FileManager.default.removeItem(at: app)
        return true
    }
}
