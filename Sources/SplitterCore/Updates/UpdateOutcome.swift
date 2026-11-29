import Foundation

public enum UpdateFailure: Equatable {
    case refusedToStart(String)
    case couldNotReachBrave(String)
    case failed(String)
    case stopped

    public var sentence: String {
        switch self {
        case .refusedToStart(let reason): return "The update did not start: \(reason)"
        case .couldNotReachBrave(let reason): return "Brave could not be reached: \(reason)"
        case .failed(let reason): return "The update failed: \(reason)"
        case .stopped: return "The update was stopped before it finished."
        }
    }
}

public enum UpdateOutcome: Equatable {
    case updated(to: String)
    case nothingToDo(master: String?)
    case updateAvailable(version: String)
    case anotherRunIsInProgress
    case failed(UpdateFailure)
}
