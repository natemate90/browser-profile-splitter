import Foundation

enum Background {
    static func result<Outcome>(of work: @escaping () throws -> Outcome) async -> Result<Outcome, Error> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result(catching: work)
                DispatchQueue.main.async { continuation.resume(returning: result) }
            }
        }
    }
}
