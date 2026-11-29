import Foundation

struct ProfileRemoval {
    let mac: Mac
    let log: LogFile

    func remove(_ plan: RemovalPlan, of profile: ProfileName, confirmation: DataDeletionConfirmation?) throws -> RemovalResult {
        let planner = ProfileRemovalPlanner(locations: mac.locations, apps: mac.apps)
        let gate = RemovalGate(ownFolders: mac.ownFolders) { planner.reasonsThatStopRemoval(of: profile) }
        try gate.requireOpen(for: plan, confirmation: confirmation)
        let removed = plan.items.map(Trash(can: mac.trash).remove)
        removed.forEach(record)
        return RemovalResult(removed: removed, notDeleted: [], reasonTheRouterStays: nil)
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
