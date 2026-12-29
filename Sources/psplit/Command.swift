import SplitterCore

enum Command: Equatable {
    case update(checkOnly: Bool)
    case autoupdate(AutoupdateCommand)
    case profile(ProfileCommand)
    case router(RouterCommand)
    case uninstall(deleteData: Bool, dryRun: Bool, assumeYes: Bool)
    case help
    case version

    static let versionText = "psplit \(ProductVersion.text)"

    static let usage = """
        usage: psplit update [--check]
               psplit autoupdate on | off | status
               psplit profile add [<Name>] [--browser brave | chrome] [--colour <#RRGGBB>] [--label <text>]
                                  [--logo <PNG or SVG file, or site>] [--use-existing-data] [--yes]
               psplit profile icon <Name> [--colour <#RRGGBB>] [--label <text>] [--logo <PNG or SVG file, or site>]
               psplit profile remove <Name> [--delete-data] [--dry-run] [--yes]
               psplit profile list
               psplit profile renew
               psplit router on | off | status
               psplit uninstall [--delete-data] [--dry-run] [--yes]
               psplit --help
               psplit --version
        """

    static let helpText = """
        psplit runs each Brave or Chrome profile as its own app and keeps Brave up to date.

        \(usage)

        update           Ask Brave for the latest version, download it, check it and make it the master.
        update --check   Say what an update would do. Nothing is changed.
        autoupdate on    Run "psplit update" each day at \(Updates.dailyRunTime) and at login.
                         It copies psplit, Launcher and LinkRouter to the BraveProfiles folder,
                         so the daily run needs no build folder.
                         It gives every launcher the current Launcher program. Run it again after you get a new psplit.
        autoupdate off   Stop the daily run and remove its installed parts. The master and the update log stay.
        autoupdate status
                         Say if the daily run is on, how the last check went and if the installed parts are current.
        profile add      Set up a new profile with an empty data folder, its own app and its own icon.
                         It asks for what you leave out, then waits for you to type yes.
                         Without a terminal it needs the name, --colour and --yes.
                         --browser chrome copies Google Chrome from /Applications. Without it, the profile uses Brave.
                         It never copies an existing Brave profile. A copied profile was seen to lose Brave's sync key.
                         --use-existing-data builds the profile around a data folder that was kept by "profile remove".
                         Nothing inside that folder is changed.
        profile icon     Give a profile a new icon. Quit the profile first.
                         Without --colour the colour stored for the profile is used again.
        profile remove   Remove one profile. Its data folder is kept.
                         --dry-run only lists what would happen. --yes skips the question that needs a typed yes.
                         --delete-data also removes the data folder. You must type delete at a terminal for that.
                         --yes never answers that question.
        profile list     List the profiles.
        profile renew    Give every launcher the Launcher program that sits next to psplit.
        router on        Install the link router app, or replace it with the current one.
        router off       Remove the link router app. Its settings stay. It stops while the router is the default browser.
        router status    Say if the router is installed, running, the default browser and current.
        uninstall        Remove everything: the daily run, the router with its settings, every launcher, the app copies,
                         the master, the icons, the logos and the logs. Profile data is kept.
                         --dry-run, --yes and --delete-data work as for "profile remove".
        --help           Show this text.
        --version        Show the version of psplit.

        --colour is six hex digits, for example "#3366CC". --color works too.
        --label is the text on the icon, 12 characters at most. The default is the start of the name.
        --logo is a PNG or SVG file, or a website whose icon is fetched over https.
        An option and its value may be written as --colour=#3366CC. Put -- before a name that starts with a dash.

        Exit status: 0 success, 1 failure, 2 wrong usage or refused start, 128 plus the signal number when stopped.
        """

    init?(arguments: [String]) {
        guard let command = try? Command.parsed(arguments) else { return nil }
        self = command
    }

    static func parsed(_ arguments: [String]) throws -> Command {
        let rest = Array(arguments.dropFirst())
        switch arguments.first {
        case "update":
            return try update(rest)
        case "autoupdate":
            return try SubcommandWord.parsed(rest, after: "autoupdate").map(Command.autoupdate) ?? .help
        case "profile":
            return try ProfileCommand.parsed(rest).map(Command.profile) ?? .help
        case "router":
            return try SubcommandWord.parsed(rest, after: "router").map(Command.router) ?? .help
        case "uninstall":
            return try uninstall(rest)
        case "help", "--help", "-h":
            return try alone(.help, rest)
        case "--version":
            return try alone(.version, rest)
        case let word?:
            throw UsageProblem("\"\(word)\" is not a command.")
        case nil:
            throw UsageProblem("a command is missing.")
        }
    }

    private static func update(_ arguments: [String]) throws -> Command {
        let words = try CommandWords(arguments, switches: ["--check"])
        if words.asksForHelp { return .help }
        if let extra = words.names.first { throw UsageProblem("\"\(extra)\" is one word too many.") }
        return .update(checkOnly: words.has("--check"))
    }

    private static func uninstall(_ arguments: [String]) throws -> Command {
        let words = try CommandWords(arguments, switches: ["--delete-data", "--dry-run", "--yes"])
        if words.asksForHelp { return .help }
        if let extra = words.names.first { throw UsageProblem("\"\(extra)\" is one word too many.") }
        return .uninstall(deleteData: words.has("--delete-data"), dryRun: words.has("--dry-run"),
                          assumeYes: words.has("--yes"))
    }

    private static func alone(_ command: Command, _ rest: [String]) throws -> Command {
        if let extra = rest.first { throw UsageProblem("\"\(extra)\" is one word too many.") }
        return command
    }
}
