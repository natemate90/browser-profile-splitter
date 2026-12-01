import Foundation

final class HeldCall {
    let isHeld = Signal()
    private let lock = NSLock()
    private let released = DispatchSemaphore(value: 0)
    private var callsBefore: Int

    init(afterCalls callsBefore: Int = 0) {
        self.callsBefore = callsBefore
    }

    func waitIfFirst() {
        lock.lock()
        let isFirst = callsBefore == 0
        callsBefore -= 1
        lock.unlock()
        guard isFirst else { return }
        isHeld.fire()
        released.wait()
    }

    func release() {
        released.signal()
    }
}
