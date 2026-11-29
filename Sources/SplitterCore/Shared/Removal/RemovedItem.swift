import Foundation

public enum RemovalOutcome: Equatable {
    case alreadyGone
    case changedSinceListed
    case movedToTrash(URL)
    case deletedForGood
    case notRemoved

    public var isProblem: Bool { self == .changedSinceListed || self == .notRemoved }
}

public struct RemovedItem: Equatable {
    public let place: URL
    public let outcome: RemovalOutcome
}
