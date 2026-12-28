import Foundation

public enum SiteMatch {
    case yes
    case no
    case unclear
}

public struct SitePattern: Equatable {
    private static let unwanted = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
    private static let pathShape = #/(/[A-Za-z0-9._~%!$&'()+,;=:@-]+)*/#

    public let text: String
    private let host: String
    private let path: [String]

    public init(_ typed: String) throws {
        let address = SitePattern.withoutScheme(typed.trimmingCharacters(in: .whitespacesAndNewlines))
        if let problem = SitePattern.problem(in: address) { throw Problem(problem) }
        let start = address.firstIndex(of: "/") ?? address.endIndex
        let host = ClickedSite.comparable(String(address[..<start]))
        guard host.count <= 253, Site.isHostName(host) else {
            throw Problem("the site must start with a whole host name, such as github.com.")
        }
        let written = address[start...]
        let path = String(written.hasSuffix("/") ? written.dropLast() : written)
        guard let names = SitePattern.names(in: path) else {
            throw Problem("the path of the site is not valid. Use a plain path, such as github.com/acme-org.")
        }
        text = host + path
        self.host = host
        self.path = names
    }

    public func match(_ site: ClickedSite) -> SiteMatch {
        guard site.host == host || site.host.hasSuffix("." + host) else { return .no }
        if path.isEmpty { return .yes }
        guard let clicked = site.path else { return .unclear }
        return clicked.starts(with: path) ? .yes : .no
    }

    func isWithin(_ wider: SitePattern) -> Bool {
        (host == wider.host || host.hasSuffix("." + wider.host)) && path.starts(with: wider.path)
    }

    private static func withoutScheme(_ address: String) -> String {
        let scheme = ["https://", "http://"].first { address.lowercased().hasPrefix($0) } ?? ""
        return String(address.dropFirst(scheme.count))
    }

    private static func problem(in address: String) -> String? {
        let host = address.prefix { $0 != "/" }
        if address.isEmpty { return "type a site, such as github.com/acme-org." }
        if address.unicodeScalars.contains(where: { unwanted.contains($0) }) {
            return "a site cannot hold spaces or control characters."
        }
        if address.contains("*") { return "a site cannot hold wildcards. Its subdomains are always included." }
        if address.contains("?") || address.contains("#") {
            return "a site cannot hold a query or a fragment. Leave out everything from the ? or # on."
        }
        if address.contains("://") { return "only http and https addresses can be used." }
        if host.contains("@") { return "a site cannot hold a user name. Leave out everything up to the @." }
        if host.contains(":") { return "a site cannot hold a port. Leave out the : and the number after it." }
        return nil
    }

    private static func names(in path: String) -> [String]? {
        guard path.wholeMatch(of: pathShape) != nil, let names = ClickedSite.resolved(path),
              names.count == path.filter({ $0 == "/" }).count else { return nil }
        return names
    }
}
