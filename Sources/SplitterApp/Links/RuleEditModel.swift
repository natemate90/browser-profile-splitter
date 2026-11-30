import Foundation
import SplitterCore

@MainActor
final class RuleEditModel: ObservableObject, Identifiable {
    @Published var site: String
    @Published private(set) var chosen: [ProfileName]

    let choices: [ProfileName]
    let activity: Activity
    private let position: Int?
    private let settings: LinksModel.Settings
    private let services: Services

    init(position: Int?, settings: LinksModel.Settings, services: Services, longWork: LongWork) {
        let rule = position.map { settings.rules[$0] }
        let chosen = rule?.profiles ?? []
        site = rule?.site.text ?? ""
        self.chosen = chosen
        choices = settings.ruleProfiles + chosen.filter { !settings.ruleProfiles.contains($0) }
        self.position = position
        self.settings = settings
        self.services = services
        activity = Activity(longWork: longWork)
    }

    var title: String { position == nil ? "New Rule" : "Edit Rule" }
    var buttonTitle: String { position == nil ? "Add Rule" : "Save" }

    var siteProblem: String? {
        guard !site.isEmpty else { return nil }
        do {
            _ = try SitePattern(site)
            return nil
        } catch {
            return PlainText.sentence(error)
        }
    }

    var canSave: Bool { !site.isEmpty && siteProblem == nil && !chosen.isEmpty && !activity.isBusy }

    func label(of profile: ProfileName) -> String {
        settings.label(of: profile)
    }

    func choose(_ profile: ProfileName, _ isChosen: Bool) {
        chosen.removeAll { $0 == profile }
        if isChosen { chosen.append(profile) }
    }

    func save() async -> Bool {
        let (services, site, chosen, position, shown) = (services, site, chosen, position, settings.rules)
        return await activity.run("Storing the rule") { messages, _ in
            let rule = try SiteRule(site: SitePattern(site), profiles: chosen)
            var rules = shown
            if let position {
                rules[position] = rule
            } else {
                rules.append(rule)
            }
            try services.router(messages).settings.setRules(rules, replacing: shown)
            return true
        } ?? false
    }
}
