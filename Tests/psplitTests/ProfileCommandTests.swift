import Foundation
import Testing
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ProfileCommandTests {
    let work: ProfileName
    let blue: IconColour
    let lab: IconLabel

    init() throws {
        work = try #require(ProfileName("Work"))
        blue = try #require(IconColour("#3366CC"))
        lab = try #require(IconLabel("Lab"))
    }

    private func profile(_ arguments: String...) -> ProfileCommand? {
        guard case .profile(let command) = Command(arguments: ["profile"] + arguments) else { return nil }
        return command
    }

    private func problem(_ arguments: String...) -> String? {
        do {
            _ = try Command.parsed(arguments)
            return nil
        } catch {
            return (error as? UsageProblem)?.message
        }
    }

    @Test func understandsAddWithEveryOption() {
        #expect(profile("add", "Work", "--colour", "#3366CC", "--label", "Lab", "--logo", "example.com", "--yes")
            == .add(name: work, colour: blue, label: lab, logo: "example.com", assumeYes: true))
    }

    @Test func understandsAddWithoutANameSoTheWizardCanAskForIt() {
        #expect(profile("add") == .add(name: nil, colour: nil, label: nil, logo: nil, assumeYes: false))
        #expect(profile("add", "--yes") == .add(name: nil, colour: nil, label: nil, logo: nil, assumeYes: true))
    }

    @Test func takesOptionsInAnyOrderAroundTheName() {
        #expect(profile("add", "--yes", "--logo", "a.png", "Work", "--color", "#3366CC")
            == .add(name: work, colour: blue, label: nil, logo: "a.png", assumeYes: true))
    }

    @Test func understandsTheBrowserOfANewProfile() {
        #expect(profile("add", "Work", "--browser", "chrome")
            == .add(name: work, colour: nil, label: nil, logo: nil, assumeYes: false, browser: .chrome))
        #expect(profile("add", "Work", "--browser=brave")
            == .add(name: work, colour: nil, label: nil, logo: nil, assumeYes: false, browser: .brave))
        #expect(problem("profile", "add", "Work", "--browser", "firefox") == "\"firefox\" is not a browser. Use brave or chrome.")
        #expect(problem("profile", "icon", "Work", "--browser", "chrome") == "\"--browser\" is not an option here.")
    }

    @Test func colorIsAnotherSpellingOfColour() {
        #expect(profile("icon", "Work", "--color", "#3366CC") == profile("icon", "Work", "--colour", "#3366CC"))
    }

    @Test func takesAnOptionAndItsValueJoinedByAnEqualsSign() {
        #expect(profile("add", "Work", "--colour=#3366CC", "--label=Lab", "--logo=https://example.com/?a=b")
            == .add(name: work, colour: blue, label: lab, logo: "https://example.com/?a=b", assumeYes: false))
        #expect(profile("icon", "Work", "--logo=") == .icon(name: work, colour: nil, label: nil, logo: ""))
    }

    @Test func twoDashesEndTheOptions() {
        #expect(profile("remove", "--dry-run", "--", "Work")
            == .remove(name: work, deleteData: false, dryRun: true, assumeYes: false))
        #expect(problem("profile", "remove", "--", "Work", "--delete-data") == "\"--delete-data\" is one name too many.")
        #expect(problem("profile", "remove", "--", "--delete-data")?.hasPrefix("\"--delete-data\" cannot be a profile name.") == true)
    }

    @Test func understandsIcon() {
        #expect(profile("icon", "Work") == .icon(name: work, colour: nil, label: nil, logo: nil))
        #expect(profile("icon", "Work", "--label", "Lab", "--logo", "~/logo.png")
            == .icon(name: work, colour: nil, label: lab, logo: "~/logo.png"))
    }

    @Test func understandsRemove() {
        #expect(profile("remove", "Work") == .remove(name: work, deleteData: false, dryRun: false, assumeYes: false))
        #expect(profile("remove", "--dry-run", "Work", "--delete-data", "--yes")
            == .remove(name: work, deleteData: true, dryRun: true, assumeYes: true))
    }

    @Test func understandsList() {
        #expect(profile("list") == .list)
    }

    @Test(arguments: [
        (["profile"], "\"profile\" needs add, icon, remove, list or renew after it."),
        (["profile", "bogus"], "\"bogus\" is not something to do with profiles."),
        (["profile", "list", "Work"], "\"Work\" is one word too many."),
        (["profile", "list", "--yes"], "\"--yes\" is not an option here."),
        (["profile", "add", "Work", "Personal"], "\"Personal\" is one name too many."),
        (["profile", "add", "Work", "--colour"], "\"--colour\" needs a value."),
        (["profile", "add", "Work", "--colour", "#112233", "--color=#445566"], "\"--color\" is given twice."),
        (["profile", "add", "Work", "--yes", "--yes"], "\"--yes\" is given twice."),
        (["profile", "add", "Work", "--yes=1"], "\"--yes\" takes no value."),
        (["profile", "add", "Work", "--force"], "\"--force\" is not an option here."),
        (["profile", "add", "Work", "--delete-data"], "\"--delete-data\" is not an option here."),
        (["profile", "add", ""], "an empty word was given where a name belongs."),
        (["profile", "add", "--name", "Work"], "\"--name\" is not an option here."),
        (["profile", "icon"], "the profile name is missing."),
        (["profile", "icon", "Work", "--yes"], "\"--yes\" is not an option here."),
        (["profile", "icon", "--pick"], "\"--pick\" is not an option here."),
        (["profile", "remove"], "the profile name is missing."),
        (["profile", "remove", ""], "an empty word was given where a name belongs."),
        (["profile", "remove", "Work", "Personal"], "\"Personal\" is one name too many."),
        (["profile", "remove", "Work", "--confirm-delete"], "\"--confirm-delete\" is not an option here."),
        (["profile", "remove", "Work", "--delete-data=yes"], "\"--delete-data\" takes no value."),
        (["profile", "remove", "-Work"], "\"-Work\" is not an option here."),
        (["update", "extra"], "\"extra\" is one word too many."),
        (["Update"], "\"Update\" is not a command."),
        ([], "a command is missing."),
    ])
    func aUsageProblemNamesTheWordThatIsWrong(_ arguments: [String], _ message: String) {
        #expect(problem(arguments) == message)
        #expect(Command(arguments: arguments) == nil)
    }

    private func problem(_ arguments: [String]) -> String? {
        do {
            _ = try Command.parsed(arguments)
            return nil
        } catch {
            return (error as? UsageProblem)?.message
        }
    }

    @Test(arguments: [
        (["profile", "add", "../Work"], "\"../Work\" cannot be a profile name. The name may only hold"),
        (["profile", "remove", "Wörk"], "\"Wörk\" cannot be a profile name. The name may only hold"),
        (["profile", "add", "Work", "--colour", "blue"], "\"blue\" cannot be a colour. The colour must look like #3366CC."),
        (["profile", "icon", "Work", "--label", "Far too long a label"], "\"Far too long a label\" cannot be a label. The label"),
        (["profile", "icon", "Work", "--label", "-x"], "\"-x\" cannot be a label. The label"),
    ])
    func aValueThatCannotBeRightIsAUsageProblemToo(_ arguments: [String], _ start: String) {
        #expect(problem(arguments)?.hasPrefix(start) == true)
    }

    @Test(arguments: [["profile", "--help"], ["profile", "-h"], ["profile", "add", "--help"], ["profile", "icon", "-h"],
                      ["profile", "remove", "Work", "--delete-data", "--help"], ["profile", "list", "--help"],
                      ["profile", "add", "--help", "Work"], ["update", "--check", "--help"], ["update", "-h"]])
    func helpMayBeAskedAnywhereAfterASubcommand(_ arguments: [String]) {
        #expect(Command(arguments: arguments) == .help)
    }

    @Test func helpAfterTwoDashesIsAName() {
        #expect(problem("profile", "remove", "--", "--help")?.hasPrefix("\"--help\" cannot be a profile name.") == true)
    }

    @Test func theHelpTextNamesEveryProfileFormAndSaysThatNoProfileIsCopied() {
        for form in ["psplit profile add [<Name>]", "psplit profile icon <Name>", "psplit profile remove <Name>",
                     "psplit profile list"] {
            #expect(Command.usage.contains(form))
        }
        #expect(Command.helpText.contains("It never copies an existing Brave profile."))
    }
}

@Suite struct ProgramTests {
    let terminal: CommandLineScene

    init() throws {
        terminal = try CommandLineScene()
    }

    @Test func wrongUsageNamesTheWordFirstThenShowsTheUsageOnStandardErrorAndEndsWith2() {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "remove", "Work", "--force") == 2)
        #expect(terminal.standardError.hasPrefix("psplit: \"--force\" is not an option here.\nusage: psplit update [--check]\n"))
        #expect(terminal.standardOutput.isEmpty)
    }

    @Test func anInvalidColourEndsWith2AndChangesNothing() {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "add", "Work", "--colour", "blue", "--yes") == 2)
        #expect(terminal.scene.names(in: terminal.locations.base).isEmpty)
    }

    @Test func helpAndVersionGoToStandardOutputAndEndWith0() {
        defer { terminal.remove() }
        #expect(terminal.run("--help") == 0)
        #expect(terminal.run("--version") == 0)
        #expect(terminal.standardOutput.contains(Command.usage) && terminal.printed(Command.versionText))
        #expect(terminal.standardError.isEmpty)
    }

    @Test func updateIsPassedOn() {
        defer { terminal.remove() }
        #expect(terminal.run("update", "--check") == 0)
        #expect(terminal.updatesAsked == [true])
    }

    @Test func listsProfilesOnePerLine() throws {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "list") == 0)
        #expect(terminal.lines == ["No profile is set up.", ""])
        terminal.forgetWhatWasPrinted()
        try terminal.scene.makeProfileAsTheBashInstallerDid("Work")
        try terminal.scene.makeProfileAsTheBashInstallerDid("Client A", version: "159.1.101.5")
        try FileManager.default.removeItem(at: terminal.locations.appCopy(of: terminal.scene.name("Client A")))
        terminal.scene.apps.running = [terminal.locations.appCopy(of: try terminal.scene.name("Work"))]
        #expect(terminal.run("profile", "list") == 0)
        #expect(terminal.lines == ["Client A  incomplete, without app copy", "Work  Brave 158.1.100.59, running", ""])
    }
}

@Suite struct ConsoleQuestionTests {
    final class Screen {
        var output = ""
        var errors = ""
        var typed: [String] = []
    }

    let screen = Screen()

    private func console(atTerminal: Bool) -> Console {
        let read: (() -> String?)? = atTerminal ? { [screen] in screen.typed.isEmpty ? nil : screen.typed.removeFirst() } : nil
        return Console(showsProgress: false, write: { [screen] in screen.output += $0 },
                       writeWarning: { [screen] in screen.errors += $0 }, readTypedLine: read)
    }

    @Test func asksNothingWithoutATerminal() {
        let console = console(atTerminal: false)
        #expect(!console.isAtTerminal)
        #expect(console.answer(to: "Type yes: ") == nil)
        #expect(!console.hears("yes", after: "Type yes: "))
        #expect(screen.errors.isEmpty && screen.output.isEmpty)
    }

    @Test func writesTheQuestionToStandardErrorWithoutANewLine() {
        screen.typed = ["yes"]
        let console = console(atTerminal: true)
        #expect(console.answer(to: "Type yes to go on: ") == "yes")
        #expect(screen.errors == "Type yes to go on: ")
        #expect(screen.output.isEmpty)
        #expect(console.answer(to: "Again: ") == nil)
    }

    @Test(arguments: [("yes", true), (" yes ", true), ("yes\t", true), ("Yes", false), ("y", false), ("yes please", false),
                      ("", false)])
    func hearsAWordWhenItIsTypedExactlyGiveOrTakeSpacesAroundIt(_ typed: String, _ isHeard: Bool) {
        screen.typed = [typed]
        #expect(console(atTerminal: true).hears("yes", after: "Type yes: ") == isHeard)
    }
}

@Suite struct ShippedCodeTests {
    private func sources() throws -> [URL] {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let folder = repository.appendingPathComponent("Sources", isDirectory: true)
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.filter { $0.pathExtension == "swift" }
    }

    @Test func theCoreNamesNoCommandLineOptionAndAsksNoQuestion() throws {
        let core = try sources().filter { $0.path.contains("/SplitterCore/Profiles/") }
        #expect(core.count > 30)
        for file in core {
            let text = try String(contentsOf: file, encoding: .utf8)
            for terminalWord in ["--", "terminal", "Type yes", "Type delete", "readLine", "exit("] {
                #expect(!text.contains(terminalWord), "\(file.lastPathComponent) holds \(terminalWord)")
            }
        }
    }
}
