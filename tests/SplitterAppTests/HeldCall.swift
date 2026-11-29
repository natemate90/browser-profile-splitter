import Foundation

final class HeldCall {
    private let lock = NSLock()
    private let released = DispatchSemaphore(value: 0)
    private var holdsTheNextCall = true
    private var someoneWaits = false

    var isWaiting: Bool {
        lock.lock()
        defer { lock.unlock() }
        return someoneWaits
    }

    func waitIfFirst() {
        lock.lock()
        let isHeld = holdsTheNextCall
        holdsTheNextCall = false
        someoneWaits = someoneWaits || isHeld
        lock.unlock()
        if isHeld { released.wait() }
    }

    func release() {
        released.signal()
    }
}
