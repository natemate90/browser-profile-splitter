import Foundation

final class SiteVisit {
    let site: Site
    private let fetcher: SiteFetcher
    private(set) var answersReceived = 0
    private(set) var wasStopped = false

    init(to site: Site, with fetcher: SiteFetcher) {
        self.site = site
        self.fetcher = fetcher
    }

    func answer(from address: SiteAddress, atMost limit: Int) -> SiteAnswer? {
        do {
            let answer = try fetcher.answer(from: address, atMost: limit, stayingIn: site)
            answersReceived += 1
            return answer
        } catch {
            wasStopped = wasStopped || error is StopRequested
            return nil
        }
    }
}
