import Foundation

struct OperationLog {
    let log: LogFile
    let now: () -> Date

    func logged<Outcome>(_ deed: String, _ work: () throws -> Outcome) throws -> Outcome {
        do {
            let outcome = try work()
            log.record("\(deed) finished.", at: now())
            return outcome
        } catch {
            log.record("\(deed) failed: \(error.localizedDescription)", at: now())
            throw error
        }
    }
}
