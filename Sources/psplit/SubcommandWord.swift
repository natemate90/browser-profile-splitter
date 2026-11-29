enum SubcommandWord {
    static func parsed<Choice>(_ arguments: [String], after group: String) throws -> Choice?
    where Choice: RawRepresentable & CaseIterable, Choice.RawValue == String {
        let words = try CommandWords(arguments)
        if words.asksForHelp { return nil }
        let choices = Choice.allCases.map(\.rawValue).joined(separator: ", ")
        guard let first = words.names.first else {
            throw UsageProblem("\"\(group)\" needs one of these after it: \(choices).")
        }
        guard let choice = Choice(rawValue: first) else {
            throw UsageProblem("\"\(first)\" cannot follow \"\(group)\". Use one of these: \(choices).")
        }
        if words.names.count > 1 { throw UsageProblem("\"\(words.names[1])\" is one word too many.") }
        return choice
    }
}
