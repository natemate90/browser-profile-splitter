import Foundation

struct UninstallRun {
    let locations: Locations
    let planner: UninstallPlanner
    let updateJob: UpdateJob
    let routerRemoval: RouterRemoval
    let now: () -> Date

    func perform(_ plan: UninstallPlan, confirmation: DataDeletionConfirmation?,
                 userSaysAnotherBrowserIsTheDefault: Bool) throws -> Uninstalled {
        try OwnFolders(locations: locations).require()
        try requireNothingStopsIt(plan, userSaysAnotherBrowserIsTheDefault)
        try requireConfirmedDataDeletion(plan, confirmation)
        let trash = Trash(locations: locations, stamp: Timestamp.compact(now()))
        let jobPiecesLeft = try updateJob.turnOff().notRemoved
        let routerFolder = plan.items.filter { $0.place == locations.router }.map { removed($0, by: trash) }
        let router = removeRouter(listedIn: plan)
        let others = plan.items.filter { $0.place != locations.router }.map { removed($0, by: trash) }
        rmdir(locations.profileData.path)
        rmdir(locations.base.path)
        return Uninstalled(updateJobPiecesNotRemoved: jobPiecesLeft, routerWasRemoved: router.wasRemoved,
                           reasonTheRouterStays: router.reasonItStays, removed: routerFolder + others)
    }

    private func requireNothingStopsIt(_ plan: UninstallPlan, _ userSaysAnotherBrowserIsTheDefault: Bool) throws {
        if let reason = planner.reasonsThatStopIt().first {
            throw Problem("\(reason) Nothing was changed.")
        }
        let routerIsPresent = Files.existsEvenAsLink(locations.routerApp)
        if routerIsPresent, planner.defaultBrowser.state == .unknown, !userSaysAnotherBrowserIsTheDefault {
            throw Problem("the default browser was not confirmed. Nothing was changed.")
        }
    }

    private func requireConfirmedDataDeletion(_ plan: UninstallPlan, _ confirmation: DataDeletionConfirmation?) throws {
        guard plan.deletesData else { return }
        guard let confirmation, confirmation.covers(plan) else {
            throw Problem("profile data is only removed after that was confirmed. Nothing was changed.")
        }
    }

    private func removed(_ item: RemovableItem, by trash: Trash) -> RemovedItem {
        RemovedItem(place: item.place, outcome: trash.remove(item))
    }

    private func removeRouter(listedIn plan: UninstallPlan) -> (wasRemoved: Bool, reasonItStays: String?) {
        if let link = plan.routerFolderLink { unlink(link.path) }
        do {
            return (try routerRemoval.removeApp(), nil)
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
