struct CommandWords {
    static let helpOptions = ["--help", "-h"]
    static let endOfOptions = "--"

    private(set) var names: [String] = []
    private(set) var asksForHelp = false
    private var values: [String: String] = [:]
    private var switchesGiven: Set<String> = []

    init(_ arguments: [String], options: [String: String] = [:], switches: Set<String> = []) throws {
        var waiting = arguments[...]
        var optionsHaveEnded = false
        while let word = waiting.popFirst() {
            if optionsHaveEnded || !word.hasPrefix("-") {
                try addName(word)
            } else if word == CommandWords.endOfOptions {
                optionsHaveEnded = true
            } else if CommandWords.helpOptions.contains(word) {
                asksForHelp = true
            } else if switches.contains(word) {
                try addSwitch(word)
            } else {
                try addOption(word, followedBy: &waiting, options: options, switches: switches)
            }
        }
    }

    func value(of option: String) -> String? {
        values[option]
    }

    func has(_ switchName: String) -> Bool {
        switchesGiven.contains(switchName)
    }

    private mutating func addName(_ word: String) throws {
        guard !word.isEmpty else { throw UsageProblem("an empty word was given where a name belongs.") }
        names.append(word)
    }

    private mutating func addSwitch(_ word: String) throws {
        guard switchesGiven.insert(word).inserted else { throw UsageProblem("\"\(word)\" is given twice.") }
    }

    private mutating func addOption(_ word: String, followedBy waiting: inout ArraySlice<String>,
                                    options: [String: String], switches: Set<String>) throws {
        let parts = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let written = parts[0]
        guard let option = options[written] else {
            let takesNoValue = switches.contains(written)
            throw UsageProblem(takesNoValue ? "\"\(written)\" takes no value." : "\"\(written)\" is not an option here.")
        }
        guard values[option] == nil else { throw UsageProblem("\"\(written)\" is given twice.") }
        guard let value = parts.count == 2 ? parts[1] : waiting.popFirst() else {
            throw UsageProblem("\"\(written)\" needs a value.")
        }
        values[option] = value
    }
}
