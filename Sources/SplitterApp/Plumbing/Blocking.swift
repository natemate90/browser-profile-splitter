enum Blocking {
    static func run<Outcome>(_ work: @escaping () throws -> Outcome) async throws -> Outcome {
        try await Task.detached(priority: .userInitiated, operation: work).value
    }
}
