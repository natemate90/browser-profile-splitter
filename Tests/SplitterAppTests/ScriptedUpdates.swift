import Foundation
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

final class ScriptedUpdates: UpdateService {
    final class Script {
        let started = Signal()
        var outcome = UpdateOutcome.updated(to: "159.1.101.5")
        var waitsUntilStopped = false
        private let lock = NSLock()
        private var asked: [Bool] = []

        var checkOnlyAsked: [Bool] {
            lock.lock()
            defer { lock.unlock() }
            return asked
        }

        fileprivate func note(checkOnly: Bool) {
            lock.lock()
            asked.append(checkOnly)
            lock.unlock()
        }
    }

    let script: Script
    let real: Updates
    let messages: MessageSink

    init(script: Script, real: Updates, messages: @escaping MessageSink) {
        self.script = script
        self.real = real
        self.messages = messages
    }

    func state(comparedWith shipped: ShippedPrograms?) throws -> UpdatesState {
        try real.state(comparedWith: shipped)
    }

    func turnOn(installing shipped: ShippedPrograms) throws -> UpdatesTurnedOn {
        try real.turnOn(installing: shipped)
    }

    func turnOff() throws -> UpdatesTurnedOff {
        try real.turnOff()
    }

    func updateNow(checkOnly: Bool, stop: StopRequest) -> UpdateOutcome {
        script.note(checkOnly: checkOnly)
        messages(.note("Downloading Brave."))
        messages(.downloaded(bytes: 50, of: 200))
        messages(.warning("Trying again in 5 seconds."))
        script.started.fire()
        guard script.waitsUntilStopped else { return script.outcome }
        try? stop.waitUntilRequested()
        return .failed(.stopped)
    }
}
