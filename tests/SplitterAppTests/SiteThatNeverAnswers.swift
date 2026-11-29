import Foundation
@testable import SplitterCore
@testable import SplitterTestSupport

final class SiteThatNeverAnswers {
    private struct Waiting: SiteFetcher {
        let stop: StopRequest
        let noteAsked: () -> Void

        func answer(from address: SiteAddress, atMost limit: Int, stayingIn site: Site) throws -> SiteAnswer {
            noteAsked()
            try stop.pause(seconds: 10)
            throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
        }
    }

    private let lock = NSLock()
    private var asked = false

    var wasAsked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    func fetcher(stoppedBy stop: StopRequest) -> SiteFetcher {
        Waiting(stop: stop) { [self] in
            lock.lock()
            asked = true
            lock.unlock()
        }
    }
}
