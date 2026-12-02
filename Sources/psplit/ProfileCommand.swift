import SplitterCore

enum ProfileCommand: Equatable {
    case add(name: ProfileName?, colour: IconColour?, label: IconLabel?, logo: String?, assumeYes: Bool,
             useExistingData: Bool = false, browser: Browser? = nil)
    case icon(name: ProfileName, colour: IconColour?, label: IconLabel?, logo: String?)
    case remove(name: ProfileName, deleteData: Bool, dryRun: Bool, assumeYes: Bool)
    case list
    case renew

    static let iconOptions = ["--colour": "colour", "--color": "colour", "--label": "label", "--logo": "logo"]
    static let addOptions = iconOptions.merging(["--browser": "browser"]) { kept, _ in kept }

    static func parsed(_ arguments: [String]) throws -> ProfileCommand? {
        let rest = Array(arguments.dropFirst())
        switch arguments.first {
        case "add": return try adding(rest)
        case "icon": return try changingIcon(rest)
        case "remove": return try removing(rest)
        case "list": return try alone(.list, rest)
        case "renew": return try alone(.renew, rest)
        case let word? where CommandWords.helpOptions.contains(word) && rest.isEmpty: return nil
        case let word?: throw UsageProblem("\"\(word)\" is not something to do with profiles.")
        case nil: throw UsageProblem("\"profile\" needs add, icon, remove, list or renew after it.")
        }
    }

    private static func adding(_ arguments: [String]) throws -> ProfileCommand? {
        let words = try CommandWords(arguments, options: addOptions, switches: ["--yes", "--use-existing-data"])
        if words.asksForHelp { return nil }
        guard words.names.count <= 1 else { throw UsageProblem("\"\(words.names[1])\" is one name too many.") }
        return .add(name: try words.names.first.map(name), colour: try colour(in: words), label: try label(in: words),
                    logo: words.value(of: "logo"), assumeYes: words.has("--yes"),
                    useExistingData: words.has("--use-existing-data"), browser: try browser(in: words))
    }

    private static func changingIcon(_ arguments: [String]) throws -> ProfileCommand? {
        let words = try CommandWords(arguments, options: iconOptions)
        if words.asksForHelp { return nil }
        return .icon(name: try onlyName(in: words), colour: try colour(in: words), label: try label(in: words),
                     logo: words.value(of: "logo"))
    }

    private static func removing(_ arguments: [String]) throws -> ProfileCommand? {
        let words = try CommandWords(arguments, switches: ["--delete-data", "--dry-run", "--yes"])
        if words.asksForHelp { return nil }
        return .remove(name: try onlyName(in: words), deleteData: words.has("--delete-data"),
                       dryRun: words.has("--dry-run"), assumeYes: words.has("--yes"))
    }

    private static func alone(_ command: ProfileCommand, _ arguments: [String]) throws -> ProfileCommand? {
        let words = try CommandWords(arguments)
        if words.asksForHelp { return nil }
        if let extra = words.names.first { throw UsageProblem("\"\(extra)\" is one word too many.") }
        return command
    }

    private static func onlyName(in words: CommandWords) throws -> ProfileName {
        guard let first = words.names.first else { throw UsageProblem("the profile name is missing.") }
        guard words.names.count == 1 else { throw UsageProblem("\"\(words.names[1])\" is one name too many.") }
        return try name(first)
    }

    private static func name(_ text: String) throws -> ProfileName {
        guard let name = ProfileName(text) else {
            throw UsageProblem("\"\(text)\" cannot be a profile name. The \(ProfileName.rule)")
        }
        return name
    }

    private static func colour(in words: CommandWords) throws -> IconColour? {
        try words.value(of: "colour").map { text in
            guard let colour = IconColour(text) else {
                throw UsageProblem("\"\(text)\" cannot be a colour. The \(IconColour.rule)")
            }
            return colour
        }
    }

    private static func browser(in words: CommandWords) throws -> Browser? {
        try words.value(of: "browser").map { text in
            guard let browser = Browser(rawValue: text) else {
                throw UsageProblem("\"\(text)\" is not a browser. Use brave or chrome.")
            }
            return browser
        }
    }

    private static func label(in words: CommandWords) throws -> IconLabel? {
        try words.value(of: "label").map { text in
            guard let label = IconLabel(text) else {
                throw UsageProblem("\"\(text)\" cannot be a label. The \(IconLabel.rule)")
            }
            return label
        }
    }
}
