import Foundation
import SplitterCore

struct RuleRow: Identifiable, Equatable {
    static let notSaved = "This is not saved yet. Press Return in the field to save it, or Escape to undo it."
    static let ruleIsGone = "This rule was changed or removed outside this list. Click a profile to add this site as "
        + "a new rule."

    let id = UUID()
    private(set) var rule: SiteRule?
    private(set) var typedSite: String?
    private(set) var problem: String?
    private var chosen: [ProfileName] = []

    init(rule: SiteRule? = nil) {
        self.rule = rule
    }

    var isStored: Bool { rule != nil }
    var isEmpty: Bool { !isStored && site.isEmpty && chosen.isEmpty }
    var site: String { typedSite ?? storedSite }
    var profiles: [ProfileName] { rule?.profiles ?? chosen }

    var name: String {
        if !site.isEmpty { return site }
        return isStored ? storedSite : "new rule"
    }

    var withoutItsRule: RuleRow? {
        guard isStored else { return self }
        guard let typedSite, !typedSite.isEmpty else { return nil }
        var row = self
        row.rule = nil
        row.chosen = []
        row.problem = RuleRow.ruleIsGone
        return row
    }

    func canToggle(_ profile: ProfileName) -> Bool {
        !isStored || profiles != [profile]
    }

    mutating func type(_ text: String) {
        guard text != site else { return }
        typedSite = text == storedSite ? nil : text
        problem = nil
    }

    mutating func restore() {
        typedSite = nil
        problem = nil
        chosen = []
    }

    mutating func markUnsaved() {
        guard typedSite != nil, problem == nil else { return }
        problem = RuleRow.notSaved
    }

    mutating func save(typed: String?, toggling profile: ProfileName?) {
        let wanted = profile.map(profilesAfterToggling) ?? profiles
        let site = typed ?? storedSite
        if !isStored {
            chosen = wanted
            guard !site.isEmpty else { return }
        }
        do {
            rule = try SiteRule(site: SitePattern(site), profiles: wanted)
            if typedSite == typed { typedSite = nil }
            problem = nil
        } catch {
            problem = PlainText.sentence(error)
        }
    }

    private var storedSite: String { rule?.site.text ?? "" }

    private func profilesAfterToggling(_ profile: ProfileName) -> [ProfileName] {
        guard canToggle(profile) else { return profiles }
        return profiles.contains(profile) ? profiles.filter { $0 != profile } : profiles + [profile]
    }
}
