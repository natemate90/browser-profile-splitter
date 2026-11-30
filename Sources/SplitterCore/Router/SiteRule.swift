import Foundation

public struct SiteRule: Equatable {
    static let kind = "site"

    public let site: SitePattern
    public let profiles: [ProfileName]

    public init(site: SitePattern, profiles: [ProfileName]) throws {
        guard !profiles.isEmpty else { throw Problem("a rule needs at least one profile.") }
        guard Set(profiles.map(\.text)).count == profiles.count else {
            throw Problem("a rule can name each profile only once.")
        }
        self.site = site
        self.profiles = profiles
    }

    init?(line: String) {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard fields.count > 2, fields[0] == SiteRule.kind, let site = try? SitePattern(fields[1]) else { return nil }
        let profiles = fields.dropFirst(2).compactMap { ProfileName($0) }
        guard profiles.count == fields.count - 2,
              let rule = try? SiteRule(site: site, profiles: profiles) else { return nil }
        self = rule
    }

    var line: String {
        ([SiteRule.kind, site.text] + profiles.map(\.text)).joined(separator: "\t")
    }
}
