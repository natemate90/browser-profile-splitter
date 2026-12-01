import Foundation

public struct RememberedRules {
    private var bytes = Data()
    private var rules: [SiteRule] = []

    public init() {}

    public mutating func current(in settings: RouterSettings) -> [SiteRule] {
        let text = settings.rulesText ?? ""
        let found = Data(text.utf8)
        if found != bytes { (bytes, rules) = (found, RouterSettings.rules(in: text)) }
        return rules
    }
}
