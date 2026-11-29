import Foundation

struct UninstallRun {
    let mac: Mac
    let output: Output

    private var locations: Locations { mac.locations }
    private var planner: UninstallPlanner { UninstallPlanner(mac: mac) }

    func perform(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?,
                 userSaysAnotherBrowserIsTheDefault: Bool) throws -> RemovalResult {
        try requireNothingStopsIt(plan, confirmation, userSaysAnotherBrowserIsTheDefault)
        let steps: [(inout Progress) -> Void] = [
            stopAndDeleteTheDailyJob,
            { quitAndDeleteTheRouter(plan, &$0) },
            { moveToTheTrash(plan.items, &$0) },
            removeFoldersLeftEmpty,
        ]
        var progress = Progress()
        steps.forEach { $0(&progress) }
        return RemovalResult(removed: progress.removed, notDeleted: plan.deletedForGood.filter(Files.existsEvenAsLink),
                             reasonTheRouterStays: progress.reasonTheRouterStays)
    }

    private struct Progress {
        var removed: [RemovedItem] = []
        var reasonTheRouterStays: String?
    }

    private func requireNothingStopsIt(_ plan: RemovalPlan, _ confirmation: DataDeletionConfirmation?,
                                       _ userSaysAnotherBrowserIsTheDefault: Bool) throws {
        let gate = RemovalGate(ownFolders: mac.ownFolders, reasonsThatStopIt: planner.reasonsThatStopIt)
        try gate.requireOpen(for: plan, confirmation: confirmation)
        let routerIsPresent = Files.existsEvenAsLink(locations.routerApp)
        if routerIsPresent, mac.defaultBrowser.state == .unknown, !userSaysAnotherBrowserIsTheDefault {
            throw Problem("the default browser was not confirmed. Nothing was changed.")
        }
    }

    private func stopAndDeleteTheDailyJob(_ progress: inout Progress) {
        output.line("Stopping the daily update run.")
        _ = try? DailyJob(mac: mac).turnOff(keepingTheLastCheck: false)
    }

    private func quitAndDeleteTheRouter(_ plan: RemovalPlan, _ progress: inout Progress) {
        if let link = planner.routerFolderLink, plan.deletedForGood.contains(link) { unlink(link.path) }
        guard Files.existsEvenAsLink(locations.routerApp) else { return }
        output.line("Quitting and removing the link router.")
        do {
            _ = try RouterRemoval(mac: mac).removeApp()
        } catch {
            progress.reasonTheRouterStays = error.localizedDescription
        }
    }

    private func moveToTheTrash(_ items: [RemovableItem], _ progress: inout Progress) {
        output.line("Moving the rest to the Trash.")
        progress.removed = items.map(Trash(can: mac.trash).remove)
    }

    private func removeFoldersLeftEmpty(_ progress: inout Progress) {
        rmdir(locations.profileData.path)
        rmdir(locations.base.path)
    }
}
