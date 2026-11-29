import Foundation

struct RemovalGate {
    let ownFolders: OwnFolders
    let reasonsThatStopIt: () -> [StopReason]

    func requireOpen(for plan: RemovalPlan, confirmation: DataDeletionConfirmation?) throws {
        try ownFolders.require()
        if let reason = reasonsThatStopIt().first {
            throw Problem("\(reason.sentence) Nothing was changed.")
        }
        guard plan.deletesData else { return }
        guard let confirmation, confirmation.covers(plan) else {
            throw Problem("profile data is only removed after that was confirmed. Nothing was changed.")
        }
    }
}
