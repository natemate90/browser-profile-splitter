import Foundation

final class SiteVisit {
    let site: Site
    private let fetcher: SiteFetcher
    private(set) var answersReceived = 0

    init(to site: Site, with fetcher: SiteFetcher) {
        self.site = site
        self.fetcher = fetcher
    }

    func answer(from address: SiteAddress, atMost limit: Int) -> SiteAnswer? {
        guard let answer = try? fetcher.answer(from: address, atMost: limit, stayingIn: site) else { return nil }
        answersReceived += 1
        return answer
    }
}
