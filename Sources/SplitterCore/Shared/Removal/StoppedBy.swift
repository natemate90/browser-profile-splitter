import Foundation

public struct StoppedBy: LocalizedError, Equatable {
    public let reason: StopReason

    public var errorDescription: String? { "\(reason.sentence) Nothing was changed." }
}
