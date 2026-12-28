import Foundation

public struct RulesAdded: Equatable {
    public let added: Int
    public let alreadyThere: Int
}

public struct RouterSettings {
    static let largestRulesFile = 1_048_576
    public static let usualSwitcherSeconds = 5.0
    public static let switcherSecondsRule = "switcher time is a number from 0 to 5."

    let folder: URL

    public init() {
        self.init(folder: Locations.ofCurrentUser.router)
    }

    init(folder: URL) {
        self.folder = folder
    }

    public var switcherSeconds: Double {
        guard let text = SmallTextFile.firstLine(of: secondsFile),
              text.wholeMatch(of: #/[0-9]([.,][0-9]{1,3})?/#) != nil,
              let value = Double(text.replacingOccurrences(of: ",", with: ".")),
              value <= 5 else { return RouterSettings.usualSwitcherSeconds }
        return value
    }

    public var profileOrder: [ProfileName] {
        SmallTextFile.lines(of: orderFile).compactMap { ProfileName($0) }
    }

    public var defaultProfile: ProfileName? {
        SmallTextFile.firstLine(of: defaultProfileFile).flatMap { ProfileName($0) }
    }

    public var rules: [SiteRule] {
        RouterSettings.rules(in: rulesText ?? "")
    }

    public var rulesProblem: String? {
        guard Files.existsEvenAsLink(rulesFile) else { return nil }
        guard let rulesText else {
            return "the rules cannot be changed or exported, because \(rulesFile.path) cannot be read. Correct or "
                + "remove that file first."
        }
        guard SmallTextFile.lines(in: rulesText).count == RouterSettings.rules(in: rulesText).count else {
            return "the rules cannot be changed or exported, because some lines in \(rulesFile.path) cannot be read. "
                + "Correct or remove those lines first."
        }
        return nil
    }

    public func setSwitcherSeconds(_ seconds: Double) throws {
        guard seconds >= 0, seconds <= 5 else {
            throw Problem("the \(RouterSettings.switcherSecondsRule)")
        }
        try SmallTextFile.replace(secondsFile, with: RouterSettings.text(of: seconds) + "\n")
    }

    public func setProfileOrder(_ profiles: [ProfileName]) throws {
        try store(profiles.map { $0.text + "\n" }.joined(), in: orderFile)
    }

    public func setDefaultProfile(_ profile: ProfileName?) throws {
        try store(profile.map { $0.text + "\n" } ?? "", in: defaultProfileFile)
    }

    public func setRules(_ rules: [SiteRule], replacing shown: [SiteRule]) throws {
        try rules.forEach(RouterSettings.checkThatItReadsBack)
        let text = rules.map { $0.line + "\n" }.joined()
        try checkThatRulesAreStill(shown)
        try store(text, in: rulesFile, atMost: RouterSettings.largestRulesFile)
    }

    public func alwaysOpen(_ site: SitePattern, in profile: ProfileName, above ruled: SitePattern?) throws {
        let stored = rules
        let rule = try SiteRule(site: site, profiles: [profile])
        var changed = stored
        if let same = stored.firstIndex(where: { $0.site == site }) {
            changed[same] = rule
        } else {
            changed.insert(rule, at: stored.firstIndex { $0.site == ruled } ?? stored.endIndex)
        }
        try setRules(changed, replacing: stored)
    }

    public func addRules(fromCSV file: URL, to shown: [SiteRule]) throws -> RulesAdded {
        let found = try RulesCSV.rules(inFile: file)
        let known = Set(shown.map(\.line))
        let new = found.filter { !known.contains($0.line) }
        try setRules(shown + new, replacing: shown)
        return RulesAdded(added: new.count, alreadyThere: found.count - new.count)
    }

    public func exportRules(_ shown: [SiteRule], toCSV file: URL) throws {
        try checkThatRulesAreStill(shown)
        try Files.replace(file, with: Data(RulesCSV.text(of: shown).utf8))
    }

    static func checkThatItReadsBack(_ rule: SiteRule) throws {
        guard rules(in: rule.line) == [rule] else {
            throw Problem("a rule cannot be stored, because it would change when it is read back. The last profile of "
                + "a rule cannot have a name that ends with a space.")
        }
    }

    static func rules(in text: String) -> [SiteRule] {
        SmallTextFile.lines(in: text).compactMap { SiteRule(line: $0) }
    }

    static func text(of seconds: Double) -> String {
        seconds.formatted(.number.precision(.fractionLength(0...3)).grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX")))
    }

    private var secondsFile: URL { folder.appendingPathComponent("switcher-seconds") }
    private var orderFile: URL { folder.appendingPathComponent("order") }
    private var rulesFile: URL { folder.appendingPathComponent("rules") }
    private var defaultProfileFile: URL { folder.appendingPathComponent("default-copy") }

    var rulesText: String? {
        SmallTextFile.text(of: rulesFile, atMost: RouterSettings.largestRulesFile)
    }

    private func checkThatRulesAreStill(_ shown: [SiteRule]) throws {
        if let rulesProblem { throw Problem(rulesProblem) }
        guard rules == shown else {
            throw Problem("the rules file was changed in the meantime. Look at the list again, then try again.")
        }
    }

    private func store(_ text: String, in file: URL, atMost largest: Int = SmallTextFile.largestSize) throws {
        guard !text.isEmpty else {
            return try removeUnlessMissing(file)
        }
        try SmallTextFile.replace(file, with: text, atMost: largest)
    }

    private func removeUnlessMissing(_ file: URL) throws {
        guard Files.existsEvenAsLink(file) else { return }
        try FileManager.default.removeItem(at: file)
    }
}
