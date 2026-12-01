import Foundation
import SplitterCore

struct RuleProfileChoice: Identifiable, Equatable {
    static let highestNumberSymbol = 50

    let profile: ProfileName
    let isInstalled: Bool
    let canChange: Bool
    private let position: Int?
    private let isOneOfSeveral: Bool
    private let ruleName: String

    init(profile: ProfileName, isInstalled: Bool, canChange: Bool, row: RuleRow) {
        self.profile = profile
        self.isInstalled = isInstalled
        self.canChange = canChange
        position = row.profiles.firstIndex(of: profile).map { $0 + 1 }
        isOneOfSeveral = row.profiles.count > 1
        ruleName = row.name
    }

    var id: String { profile.text }
    var isSelected: Bool { position != nil }
    var title: String { isInstalled ? profile.text : "\(profile.text) (missing)" }
    var help: String { hint.isEmpty ? title : "\(title). \(hint)" }
    var spokenName: String { "\(title), \(ruleName)" }

    var hint: String {
        if !canChange { return "A rule needs at least one profile. Turn on another one first." }
        guard let position, isOneOfSeveral else { return "" }
        return "Number \(position) in this rule."
    }

    var selectedSymbol: String? {
        guard let position else { return nil }
        let hasNumber = isOneOfSeveral && position <= RuleProfileChoice.highestNumberSymbol
        return hasNumber ? "\(position).circle.fill" : "checkmark.circle.fill"
    }

    var initials: String {
        let words = profile.text.split { $0 == " " || $0 == "-" }
        return words.count > 1 ? words.prefix(2).map { String($0.prefix(1)) }.joined() : String(profile.text.prefix(2))
    }
}
