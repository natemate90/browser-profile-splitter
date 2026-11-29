import Foundation

final class HeldCall {
    let isHeld = Signal()
    private let lock = NSLock()
    private let released = DispatchSemaphore(value: 0)
    private var holdsTheNextCall = true

    func waitIfFirst() {
        lock.lock()
        let isFirst = holdsTheNextCall
        holdsTheNextCall = false
        lock.unlock()
        guard isFirst else { return }
        isHeld.fire()
        released.wait()
    }

    func release() {
        released.signal()
    }
}
