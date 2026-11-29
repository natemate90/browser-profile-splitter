import Foundation

public struct Uninstalled: Equatable {
    public let updateJobPiecesNotRemoved: [URL]
    public let routerWasRemoved: Bool
    public let reasonTheRouterStays: String?
    public let removed: [RemovedItem]

    public var problemCount: Int {
        removed.filter(\.outcome.isProblem).count + (updateJobPiecesNotRemoved.isEmpty ? 0 : 1)
            + (reasonTheRouterStays == nil ? 0 : 1)
    }
}
