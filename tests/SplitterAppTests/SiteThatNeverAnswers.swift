import Foundation
@testable import SplitterCore
@testable import SplitterTestSupport

final class SiteThatNeverAnswers {
    private struct Waiting: SiteFetcher {
        let stop: StopRequest
        let wasAsked: Signal

        func answer(from address: SiteAddress, atMost limit: Int, stayingIn site: Site) throws -> SiteAnswer {
            wasAsked.fire()
            try stop.waitUntilRequested()
            throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
        }
    }

    let wasAsked = Signal()

    func fetcher(stoppedBy stop: StopRequest) -> SiteFetcher {
        Waiting(stop: stop, wasAsked: wasAsked)
    }
}
