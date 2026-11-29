import Foundation

public struct Uninstall {
    let mac: Mac
    let output: Output

    public init(messages: @escaping MessageSink = { _ in }) {
        self.init(mac: .real, output: Output(sendingTo: messages))
    }

    init(mac: Mac, output: Output = .silent) {
        self.mac = mac
        self.output = output
    }

    public func plan(deletingData: Bool) throws -> RemovalPlan {
        try mac.ordinaryUser.require()
        return try UninstallPlanner(mac: mac).plan(deletingData: deletingData)
    }

    public func perform(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?,
                        userSaysAnotherBrowserIsTheDefault: Bool) throws -> RemovalResult {
        try mac.ordinaryUser.require()
        guard plan.subject == .everything else {
            throw Problem("this plan does not remove everything. Nothing was changed.")
        }
        return try UninstallRun(mac: mac, output: output)
            .perform(plan, confirmation: confirmation,
                     userSaysAnotherBrowserIsTheDefault: userSaysAnotherBrowserIsTheDefault)
    }
}
