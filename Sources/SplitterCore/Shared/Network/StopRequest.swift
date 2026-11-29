import Foundation

struct StopRequested: LocalizedError, Equatable {
    var errorDescription: String? { "it was stopped before it finished." }
}

public final class StopRequest {
    private let condition = NSCondition()
    private var isRequested = false
    private var cancelRunningWork: (() -> Void)?

    public init() {}

    public func request() {
        condition.lock()
        isRequested = true
        let cancel = cancelRunningWork
        condition.broadcast()
        condition.unlock()
        cancel?()
    }

    func check() throws {
        if wasRequested { throw StopRequested() }
    }

    func pause(seconds: TimeInterval) throws {
        let end = Date().addingTimeInterval(seconds)
        condition.lock()
        while !isRequested, condition.wait(until: end) {}
        condition.unlock()
        try check()
    }

    func cancelling(with cancel: @escaping () -> Void, _ work: () -> Void) throws {
        if setCancel(cancel) { cancel() }
        work()
        setCancel(nil)
        try check()
    }

    private var wasRequested: Bool {
        condition.lock()
        defer { condition.unlock() }
        return isRequested
    }

    @discardableResult
    private func setCancel(_ cancel: (() -> Void)?) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        cancelRunningWork = cancel
        return isRequested
    }
}
