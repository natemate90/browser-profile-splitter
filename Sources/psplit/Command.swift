enum Command: Equatable {
    case update(checkOnly: Bool)
    case help
    case version

    static let versionText = "psplit 0.1"

    static let usage = """
        usage: psplit update [--check]
               psplit --help
               psplit --version
        """

    static let helpText = """
        psplit keeps the Brave copy that every profile is made from up to date.

        \(usage)

        update           Ask Brave for the latest version, download it, check it and make it the master.
        update --check   Say what an update would do. Nothing is changed.
        --help           Show this text.
        --version        Show the version of psplit.

        Exit status: 0 success, 1 failure, 2 wrong usage or refused start, 128 plus the signal number when stopped.
        """

    init?(arguments: [String]) {
        switch arguments {
        case ["update"]: self = .update(checkOnly: false)
        case ["update", "--check"]: self = .update(checkOnly: true)
        case ["--help"], ["-h"], ["help"], ["update", "--help"], ["update", "-h"]: self = .help
        case ["--version"]: self = .version
        default: return nil
        }
    }
}
