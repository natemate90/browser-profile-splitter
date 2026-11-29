import Foundation
import SplitterCore

protocol UninstallService {
    func plan(deletingData: Bool) throws -> RemovalPlan
    func perform(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?,
                 userSaysAnotherBrowserIsTheDefault: Bool) throws -> RemovalResult
}

extension Uninstall: UninstallService {}
