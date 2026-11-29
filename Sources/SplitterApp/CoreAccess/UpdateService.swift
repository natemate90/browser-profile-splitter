import Foundation
import SplitterCore

protocol UpdateService {
    func state(comparedWith shipped: ShippedPrograms?) throws -> UpdatesState
    func turnOn(installing shipped: ShippedPrograms) throws -> UpdatesTurnedOn
    func turnOff() throws -> UpdatesTurnedOff
    func updateNow(checkOnly: Bool, stop: StopRequest) -> UpdateOutcome
}

extension Updates: UpdateService {}
