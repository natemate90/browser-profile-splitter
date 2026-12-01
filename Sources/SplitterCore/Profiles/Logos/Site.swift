import Foundation

struct Site {
    private static let hostName =
        #/[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+/#

    let root: String

    init?(startingAt address: SiteAddress) {
        let host = address.host.lowercased()
        let root = host.hasPrefix("www.") ? String(host.dropFirst("www.".count)) : host
        guard Site.isHostName(root) else { return nil }
        self.root = root
    }

    static func isHostName(_ text: String) -> Bool {
        text.wholeMatch(of: hostName) != nil
    }

    func holds(_ address: SiteAddress) -> Bool {
        let host = address.host.lowercased()
        return Site.isHostName(host) && (host == root || host.hasSuffix("." + root))
    }

    func holds(_ address: URL) -> Bool {
        SiteAddress(address.absoluteString).map(holds) ?? false
    }

    func address(_ text: String) -> SiteAddress? {
        SiteAddress(text).flatMap { holds($0) ? $0 : nil }
    }

    func address(of link: String, foundAt base: SiteAddress) -> SiteAddress? {
        let withoutSpace = link.components(separatedBy: .whitespacesAndNewlines).joined()
        let withoutFragment = String(withoutSpace.prefix { $0 != "#" })
        guard !withoutFragment.isEmpty, let page = base.url,
              let target = URL(string: withoutFragment, relativeTo: page) else { return nil }
        return address(target.absoluteURL.absoluteString)
    }
}
