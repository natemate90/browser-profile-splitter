import Foundation

struct StopRequested: Error, Equatable {
    let signal: Int32
}

final class StopRequest {
    private let condition = NSCondition()
    private var signal: Int32?
    private var cancelRunningWork: (() -> Void)?

    func request(bySignal signal: Int32) {
        condition.lock()
        if self.signal == nil { self.signal = signal }
        let cancel = cancelRunningWork
        condition.broadcast()
        condition.unlock()
        cancel?()
    }

    func check() throws {
        if let signal = requestedSignal { throw StopRequested(signal: signal) }
    }

    func pause(seconds: Int) throws {
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        condition.lock()
        while signal == nil, condition.wait(until: end) {}
        condition.unlock()
        try check()
    }

    func cancelling(with cancel: @escaping () -> Void, _ work: () -> Void) throws {
        if setCancel(cancel) != nil { cancel() }
        work()
        setCancel(nil)
        try check()
    }

    private var requestedSignal: Int32? {
        condition.lock()
        defer { condition.unlock() }
        return signal
    }

    @discardableResult
    private func setCancel(_ cancel: (() -> Void)?) -> Int32? {
        condition.lock()
        defer { condition.unlock() }
        cancelRunningWork = cancel
        return signal
    }
}
