import Foundation

enum FetchFailure: Error, Equatable {
    case noAnswer(reason: String)
    case largerThanAllowed
}

protocol Fetcher {
    func smallAnswer(from address: URL, atMost limit: Int) throws -> Data
    func download(_ address: URL, to file: URL, atMost limit: Int, progress: @escaping (Int) -> Void) throws
}

struct Retries {
    static let waits = [5, 15, 45]

    let pause: (Int) throws -> Void

    func attempt<Answer>(sayingBeforeEachWait announce: (Int) -> Void, _ ask: () throws -> Answer) throws -> Answer {
        for wait in Retries.waits {
            do {
                return try ask()
            } catch FetchFailure.noAnswer {
                announce(wait)
                try pause(wait)
            }
        }
        return try ask()
    }
}
