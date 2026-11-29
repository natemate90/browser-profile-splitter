import Foundation

public struct Uninstall {
    let tools: SystemTools

    public init() {
        tools = .onThisMac
    }

    init(tools: SystemTools) {
        self.tools = tools
    }

    public func plan(deletingData: Bool) throws -> UninstallPlan {
        try tools.ordinaryUser.require()
        return try planner.plan(deletingData: deletingData)
    }

    public func perform(_ plan: UninstallPlan, confirmation: DataDeletionConfirmation?,
                        userSaysAnotherBrowserIsTheDefault: Bool) throws -> Uninstalled {
        try tools.ordinaryUser.require()
        let updateJob = UpdateJob(locations: locations, agent: tools.updaterAgent, pause: tools.pause)
        let routerRemoval = RouterRemoval(locations: locations, tools: tools.tools, processes: tools.routerProcesses,
                                          pause: tools.pause)
        return try UninstallRun(locations: locations, planner: planner, updateJob: updateJob,
                                routerRemoval: routerRemoval, now: tools.now)
            .perform(plan, confirmation: confirmation,
                     userSaysAnotherBrowserIsTheDefault: userSaysAnotherBrowserIsTheDefault)
    }

    private var locations: Locations { tools.locations }

    private var planner: UninstallPlanner {
        UninstallPlanner(locations: locations, apps: tools.apps, routerProcesses: tools.routerProcesses,
                         defaultBrowser: tools.defaultBrowser)
    }
}
