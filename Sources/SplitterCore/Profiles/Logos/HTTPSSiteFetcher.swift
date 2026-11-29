import Foundation

struct HTTPSSiteFetcher: SiteFetcher {
    static let mostRedirects = 3

    let stop: StopRequest
    var configuration: URLSessionConfiguration = .ephemeral

    func answer(from address: SiteAddress, atMost limit: Int, stayingIn site: Site) throws -> SiteAnswer {
        guard site.holds(address), let place = address.url else {
            throw FetchFailure.noAnswer(reason: FetchReason.sentElsewhere)
        }
        let staysInSite = RedirectPolicy.follow(atMost: HTTPSSiteFetcher.mostRedirects, onlyTo: site.holds)
        let fetcher = HTTPSFetcher(stop: stop, redirects: staysInSite, configuration: configuration)
        let answer = try fetcher.answer(from: place, atMost: limit, within: .forWebsites)
        guard let answeredFrom = site.address(answer.address.absoluteString) else {
            throw FetchFailure.noAnswer(reason: FetchReason.sentElsewhere)
        }
        guard !answer.bytes.isEmpty else {
            throw FetchFailure.noAnswer(reason: FetchReason.serverError)
        }
        return SiteAnswer(bytes: answer.bytes, address: answeredFrom)
    }
}
