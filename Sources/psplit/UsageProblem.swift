struct UsageProblem: Error, Equatable {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
