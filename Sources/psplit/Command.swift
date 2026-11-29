enum Command: Equatable {
    case update(checkOnly: Bool)
    case profile(ProfileCommand)
    case help
    case version

    static let versionText = "psplit 0.1"

    static let usage = """
        usage: psplit update [--check]
               psplit profile add [<Name>] [--colour <#RRGGBB>] [--label <text>] [--logo <PNG file or site>] [--yes]
               psplit profile icon <Name> [--colour <#RRGGBB>] [--label <text>] [--logo <PNG file or site>]
               psplit profile remove <Name> [--delete-data] [--dry-run] [--yes]
               psplit profile list
               psplit --help
               psplit --version
        """

    static let helpText = """
        psplit runs each Brave profile as its own app and keeps their Brave up to date.

        \(usage)

        update           Ask Brave for the latest version, download it, check it and make it the master.
        update --check   Say what an update would do. Nothing is changed.
        profile add      Set up a new profile with an empty data folder, its own app and its own icon.
                         It asks for what you leave out, then waits for you to type yes.
                         Without a terminal it needs the name, --colour and --yes.
                         It never copies an existing Brave profile. A copied profile was seen to lose Brave's sync key.
        profile icon     Give a profile a new icon. Quit the profile first.
                         Without --colour the colour stored for the profile is used again.
        profile remove   Remove one profile. Its data folder is kept.
                         --dry-run only lists what would happen. --yes skips the question that needs a typed yes.
                         --delete-data also removes the data folder. You must type delete at a terminal for that.
                         --yes never answers that question.
        profile list     List the profiles.
        --help           Show this text.
        --version        Show the version of psplit.

        --colour is six hex digits, for example "#3366CC". --color works too.
        --label is the text on the icon, 12 characters at most. The default is the start of the name.
        --logo is a PNG file, or a website whose icon is fetched over https.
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
        case "profile":
            return try ProfileCommand.parsed(rest).map(Command.profile) ?? .help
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

    private static func alone(_ command: Command, _ rest: [String]) throws -> Command {
        if let extra = rest.first { throw UsageProblem("\"\(extra)\" is one word too many.") }
        return command
    }
}
