import SplitterCore

enum LinkTarget: Equatable {
    case usual
    case only([BraveCopy])
}

struct RuleAnswer: Equatable {
    static let noRule = RuleAnswer(target: .usual, match: .none)

    let target: LinkTarget
    let match: RuleMatch
    var site: SitePattern?

    static func of(_ link: Link, following rules: [SiteRule], in places: RouterPlaces) -> RuleAnswer {
        guard let site = link.site else { return noRule }
        lazy var installed = BraveCopy.installed(in: places)
        var answer = noRule
        for rule in rules {
            switch rule.site.match(site) {
            case .no:
                continue
            case .unclear:
                return noRule
            case .yes:
                let copies = rule.profiles.compactMap { profile in installed.first { $0.shortName == profile.text } }
                if !copies.isEmpty { return RuleAnswer(target: .only(copies), match: .site, site: rule.site) }
                answer = RuleAnswer(target: .usual, match: .missingProfile)
            }
        }
        return answer
    }
}
