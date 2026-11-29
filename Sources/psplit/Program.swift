import SplitterCore

struct Program {
    static let succeeded: Int32 = 0
    static let wrongUsage: Int32 = 2

    let console: Console
    let profiles: () -> Profiles
    let update: (_ checkOnly: Bool) -> Int32

    func run(_ arguments: [String]) -> Int32 {
        do {
            return run(try Command.parsed(arguments))
        } catch {
            let said = (error as? UsageProblem)?.message ?? "the command could not be read."
            console.warning("psplit: \(said)")
            console.warning(Command.usage)
            return Program.wrongUsage
        }
    }

    private func run(_ command: Command) -> Int32 {
        switch command {
        case .update(let checkOnly):
            return update(checkOnly)
        case .profile(let command):
            return ProfileRunner(profiles: profiles(), console: console).run(command)
        case .help:
            console.line(Command.helpText)
            return Program.succeeded
        case .version:
            console.line(Command.versionText)
            return Program.succeeded
        }
    }
}
