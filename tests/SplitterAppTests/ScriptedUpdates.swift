import Foundation
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

final class ScriptedUpdates: UpdateService {
    final class Script {
        var outcome = UpdateOutcome.updated(to: "159.1.101.5")
        var waitsUntilStopped = false
        private(set) var checkOnlyAsked: [Bool] = []

        fileprivate func note(checkOnly: Bool) {
            checkOnlyAsked.append(checkOnly)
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
        guard script.waitsUntilStopped else { return script.outcome }
        do {
            try stop.pause(seconds: 10)
            return .failed(.failed("the test was not stopped."))
        } catch {
            return .failed(.stopped)
        }
    }
}
