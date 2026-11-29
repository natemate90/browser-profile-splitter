import Foundation

public struct DataDeletionConfirmation {
    private let planIdentity: UUID
    private let dataFolders: [URL]

    public init?(userConfirmedDeletingTheDataListedIn plan: RemovalPlan) {
        guard plan.deletesData, let dataFolder = plan.dataFolder else { return nil }
        planIdentity = plan.identity
        dataFolders = [dataFolder]
    }

    public init?(userConfirmedDeletingTheDataListedIn plan: UninstallPlan) {
        guard plan.deletesData, !plan.profileData.isEmpty else { return nil }
        planIdentity = plan.identity
        dataFolders = plan.profileData.map(\.folder)
    }

    func covers(_ plan: RemovalPlan) -> Bool {
        plan.deletesData && plan.identity == planIdentity && plan.dataFolder.map { [$0] } == dataFolders
    }

    func covers(_ plan: UninstallPlan) -> Bool {
        plan.deletesData && plan.identity == planIdentity && plan.profileData.map(\.folder) == dataFolders
    }
}
