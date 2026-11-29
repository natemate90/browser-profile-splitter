import Foundation

struct SiteAnswer {
    let bytes: Data
    let address: SiteAddress
}

protocol SiteFetcher {
    func answer(from address: SiteAddress, atMost limit: Int, stayingIn site: Site) throws -> SiteAnswer
}
