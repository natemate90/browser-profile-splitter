import Foundation

struct ProfileRemoval {
    let locations: Locations
    let planner: RemovalPlanner
    let log: LogFile
    let now: () -> Date

    func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?) throws -> [RemovedItem] {
        try planner.requireFoldersThatAreOwnAndNoLinks()
        if let reason = planner.reasonsThatStopRemoval(of: plan.profile).first {
            throw Problem("\(reason) Nothing was changed.")
        }
        if plan.deletesData {
            guard let confirmation, confirmation.covers(plan) else {
                throw Problem("the data folder of \"\(plan.profile.text)\" is only removed after that was confirmed. "
                    + "Nothing was changed.")
            }
        }
        let trash = Trash(locations: locations, stamp: Timestamp.compact(now()))
        return plan.items.map { item in
            let removed = RemovedItem(place: item.place, outcome: trash.remove(item))
            record(removed)
            return removed
        }
    }

    private func record(_ item: RemovedItem) {
        switch item.outcome {
        case .alreadyGone:
            log.record("Already gone: \(item.place.path)")
        case .changedSinceListed:
            log.record("Left alone, it changed since the list was made: \(item.place.path)")
        case .movedToTrash(let target):
            log.record("Moved \(item.place.path) to the Trash as \(target.path)")
        case .deletedForGood:
            log.record("Deleted for good, the Trash did not take it: \(item.place.path)")
        case .notRemoved:
            log.record("Could not remove: \(item.place.path)")
        }
    }
}
