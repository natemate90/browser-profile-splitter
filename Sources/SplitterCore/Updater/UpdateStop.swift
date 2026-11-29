import Foundation

struct UpdateStop: Error, Equatable {
    let result: UpdateStatus.Result
    let reason: String

    static func failed(_ reason: String) -> UpdateStop {
        UpdateStop(result: .failed, reason: reason)
    }

    static func network(_ reason: String) -> UpdateStop {
        UpdateStop(result: .network, reason: reason)
    }
}
