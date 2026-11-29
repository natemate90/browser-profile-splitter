import Foundation
import SplitterCore

protocol ProfileService {
    func list() throws -> [ProfileSummary]
    func open(_ name: ProfileName) throws
    func quit(_ name: ProfileName) throws
    func requireNoProfile(named name: ProfileName, usingExistingData: Bool) throws
    func dataKeptWithoutProfile(named name: ProfileName) throws -> URL?
    func storedLogo(of name: ProfileName) throws -> URL?
    func findLogo(_ source: String, stop: StopRequest) throws -> LogoSearchOutcome
    func add(_ request: NewProfile, launcher: URL) throws -> AddedProfile
    func changeIcon(_ request: IconRequest, launcher: URL) throws
    func renewLaunchers(with launcher: URL) throws -> RenewedLaunchers
    func removalPlan(for name: ProfileName, deletingData: Bool) throws -> RemovalPlan
    func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?) throws -> RemovalResult
}

extension Profiles: ProfileService {}
