import SplitterCore

struct Program {
    static let succeeded: Int32 = 0
    static let failed: Int32 = 1
    static let wrongUsage: Int32 = 2

    let console: Console
    let programs: ShippedPrograms
    let profiles: () -> Profiles
    let updates: () -> Updates
    let router: () -> RouterSetup
    let uninstall: () -> Uninstall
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
        case .autoupdate(let command):
            return status { try AutoupdateRunner(updates: updates(), programs: programs, console: console).run(command) }
        case .profile(let command):
            return ProfileRunner(profiles: profiles(), launcher: programs.launcher, console: console).run(command)
        case .router(let command):
            return status { try RouterRunner(router: router(), programs: programs, console: console).run(command) }
        case .uninstall(let deleteData, let dryRun, let assumeYes):
            return status { try removeEverything(deletingData: deleteData, dryRun: dryRun, assumeYes: assumeYes) }
        case .help:
            console.line(Command.helpText)
            return Program.succeeded
        case .version:
            console.line(Command.versionText)
            return Program.succeeded
        }
    }

    private func removeEverything(deletingData: Bool, dryRun: Bool, assumeYes: Bool) throws {
        let uninstall = uninstall()
        let plan = try uninstall.plan(deletingData: deletingData)
        try RemovalRunner(console: console).run(plan, dryRun: dryRun, assumeYes: assumeYes) { confirmation, anotherBrowser in
            try uninstall.perform(plan, confirmation: confirmation, userSaysAnotherBrowserIsTheDefault: anotherBrowser)
        }
    }

    private func status(of work: () throws -> Void) -> Int32 {
        do {
            try work()
            return Program.succeeded
        } catch {
            console.warning("Stopped: \(error.localizedDescription)")
            return Program.failed
        }
    }
}
