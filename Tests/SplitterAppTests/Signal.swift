import Foundation

final class Signal {
    private let lock = NSLock()
    private var hasFired = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func fire() {
        lock.lock()
        hasFired = true
        let resumed = waiting
        waiting = []
        lock.unlock()
        resumed.forEach { $0.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            let firedAlready = hasFired
            if !firedAlready { waiting.append(continuation) }
            lock.unlock()
            if firedAlready { continuation.resume() }
        }
    }
}
