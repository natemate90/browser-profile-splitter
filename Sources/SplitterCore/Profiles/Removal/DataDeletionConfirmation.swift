import Foundation

public struct DataDeletionConfirmation {
    private let planIdentity: UUID
    private let dataFolder: URL

    public init?(userConfirmedDeletingTheDataListedIn plan: RemovalPlan) {
        guard plan.deletesData, let dataFolder = plan.dataFolder else { return nil }
        planIdentity = plan.identity
        self.dataFolder = dataFolder
    }

    func covers(_ plan: RemovalPlan) -> Bool {
        plan.deletesData && plan.identity == planIdentity && plan.dataFolder == dataFolder
    }
}
