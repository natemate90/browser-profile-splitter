import Foundation

struct RouterRemoval {
    let locations: Locations
    let tools: ToolRunner
    let processes: RouterProcesses
    let pause: (TimeInterval) -> Void

    func removeApp() throws -> Bool {
        let app = locations.routerApp
        guard Files.existsEvenAsLink(app) else { return false }
        try RouterApp.requireRouterOrNothing(at: app)
        guard processes.quit(app, waitingWith: pause) else {
            throw Problem("the router is still running. Quit it in Activity Monitor and run this again.")
        }
        _ = try? tools.run(RouterApp.launchServicesRegister, ["-u", app.path])
        try FileManager.default.removeItem(at: app)
        return true
    }
}
