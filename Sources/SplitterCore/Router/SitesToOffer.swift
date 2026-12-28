public enum SitesToOffer {
    static let sitesWithOrganisationsInThePath: Set<String> = ["bitbucket.org", "github.com", "gitlab.com", "linear.app"]

    public static func list(for clicked: ClickedSite, under ruled: SitePattern?) -> [SitePattern] {
        guard let path = clicked.path else { return [] }
        let host = clicked.host.hasPrefix("www.") ? String(clicked.host.dropFirst(4)) : clicked.host
        var sites = [host]
        if sitesWithOrganisationsInThePath.contains(host), let organisation = path.first, !organisation.isEmpty {
            sites.insert(host + "/" + organisation, at: 0)
        }
        let offered = sites.compactMap { try? SitePattern($0) }.filter { $0.match(clicked) == .yes }
        guard let ruled else { return offered }
        let narrower = offered.filter { $0 != ruled && $0.isWithin(ruled) }
        return narrower + [ruled]
    }
}
