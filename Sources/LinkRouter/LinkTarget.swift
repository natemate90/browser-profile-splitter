import SplitterCore

enum LinkTarget: Equatable {
    case usual
    case only([BraveCopy])
}

struct RuleAnswer: Equatable {
    let target: LinkTarget
    let match: RuleMatch

    init(for link: Link, in places: RouterPlaces) {
        let matching = link.site.map { site in places.settings.rules.filter { $0.site.matches(site) } } ?? []
        let installed = matching.isEmpty ? [] : BraveCopy.installed(in: places)
        let usable = matching.map { rule in
            rule.profiles.compactMap { profile in installed.first { $0.shortName == profile.text } }
        }
        if let copies = usable.first(where: { !$0.isEmpty }) {
            target = .only(copies)
            match = .site
        } else {
            target = .usual
            match = matching.isEmpty ? .none : .missingProfile
        }
    }
}
