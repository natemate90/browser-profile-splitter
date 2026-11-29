import Foundation
import SplitterCore

final class UpdateRunner {
    static let succeeded: Int32 = 0
    static let failed: Int32 = 1
    static let refusedToStart: Int32 = 2
    static let stoppedBySignalBase: Int32 = 128

    private let stop = StopRequest()
    private let lock = NSLock()
    private var signalThatStoppedIt: Int32?

    func run(checkOnly: Bool, on console: Console) -> Int32 {
        let updates = Updates(messages: console.show)
        let signals = [SIGINT, SIGTERM, SIGHUP].map(stopWhenSignalled)
        defer { signals.forEach { $0.cancel() } }
        return exitStatus(after: updates.updateNow(checkOnly: checkOnly, stop: stop))
    }

    func exitStatus(after outcome: UpdateOutcome) -> Int32 {
        switch outcome {
        case .updated, .nothingToDo, .updateAvailable, .anotherRunIsInProgress:
            return UpdateRunner.succeeded
        case .failed(.refusedToStart):
            return UpdateRunner.refusedToStart
        case .failed(.stopped):
            return UpdateRunner.stoppedBySignalBase + (noted() ?? SIGTERM)
        case .failed:
            return UpdateRunner.failed
        }
    }

    func note(_ number: Int32) {
        lock.lock()
        if signalThatStoppedIt == nil { signalThatStoppedIt = number }
        lock.unlock()
        stop.request()
    }

    private func noted() -> Int32? {
        lock.lock()
        defer { lock.unlock() }
        return signalThatStoppedIt
    }

    private func stopWhenSignalled(by number: Int32) -> DispatchSourceSignal {
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        source.setEventHandler { [weak self] in self?.note(number) }
        source.resume()
        return source
    }
}
