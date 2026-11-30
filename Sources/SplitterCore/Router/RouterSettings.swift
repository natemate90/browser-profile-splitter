import Foundation

public struct RouterSettings {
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
        RouterSettings.rules(in: SmallTextFile.lines(of: rulesFile))
    }

    public var rulesProblem: String? {
        guard Files.existsEvenAsLink(rulesFile) else { return nil }
        guard SmallTextFile.text(of: rulesFile) != nil else {
            return "the rules cannot be changed, because \(rulesFile.path) cannot be read. Correct or remove that "
                + "file first."
        }
        guard SmallTextFile.lines(of: rulesFile).count == rules.count else {
            return "the rules cannot be changed, because some lines in \(rulesFile.path) cannot be read. Correct or "
                + "remove those lines first."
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
        if let rulesProblem { throw Problem(rulesProblem) }
        guard self.rules == shown else {
            throw Problem("the rules file was changed in the meantime. Look at the list again, then make your change.")
        }
        let text = rules.map { $0.line + "\n" }.joined()
        guard RouterSettings.rules(in: SmallTextFile.lines(in: text)) == rules else {
            throw Problem("a rule cannot be stored, because it would change when it is read back. The last profile of "
                + "a rule cannot have a name that ends with a space.")
        }
        try store(text, in: rulesFile)
    }

    private static func rules(in lines: [String]) -> [SiteRule] {
        lines.compactMap { SiteRule(line: $0) }
    }

    static func text(of seconds: Double) -> String {
        seconds.formatted(.number.precision(.fractionLength(0...3)).grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX")))
    }

    private var secondsFile: URL { folder.appendingPathComponent("switcher-seconds") }
    private var orderFile: URL { folder.appendingPathComponent("order") }
    private var rulesFile: URL { folder.appendingPathComponent("rules") }
    private var defaultProfileFile: URL { folder.appendingPathComponent("default-copy") }

    private func store(_ text: String, in file: URL) throws {
        guard !text.isEmpty else {
            return try removeUnlessMissing(file)
        }
        try SmallTextFile.replace(file, with: text)
    }

    private func removeUnlessMissing(_ file: URL) throws {
        guard Files.existsEvenAsLink(file) else { return }
        try FileManager.default.removeItem(at: file)
    }
}
