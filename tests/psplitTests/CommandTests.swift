import Testing
@testable import psplit

@Suite struct CommandTests {
    @Test func understandsTheTwoUpdateForms() {
        #expect(Command(arguments: ["update"]) == .update(checkOnly: false))
        #expect(Command(arguments: ["update", "--check"]) == .update(checkOnly: true))
    }

    @Test(arguments: [["--help"], ["-h"], ["help"], ["update", "--help"], ["update", "-h"]])
    func understandsAskingForHelp(_ arguments: [String]) {
        #expect(Command(arguments: arguments) == .help)
    }

    @Test func understandsAskingForTheVersion() {
        #expect(Command(arguments: ["--version"]) == .version)
        #expect(Command.versionText.hasPrefix("psplit "))
    }

    @Test(arguments: [[], ["--check"], ["update", "--check", "--check"], ["update", "check"], ["update", "--force"],
                      ["Update"], ["update", ""], ["--version", "update"], ["update", "--check", "extra"]])
    func refusesEverythingElse(_ arguments: [String]) {
        #expect(Command(arguments: arguments) == nil)
    }

    @Test func theInternalOptionOfTheBashUpdaterIsWrongUsage() {
        #expect(Command(arguments: ["update", "--holding-lock"]) == nil)
    }

    @Test func theHelpTextNamesEveryForm() {
        #expect(Command.helpText.contains(Command.usage))
        #expect(Command.usage.contains("psplit update [--check]"))
    }
}

@Suite struct ConsoleTests {
    final class Screen {
        var text = ""
        var warnings = ""
    }

    let screen = Screen()

    private func console(showsProgress: Bool) -> Console {
        Console(showsProgress: showsProgress, write: { [screen] in screen.text += $0 },
                writeWarning: { [screen] in screen.warnings += $0 })
    }

    @Test func drawsABarThatFillsUpOnATerminal() {
        let console = console(showsProgress: true)
        console.line("Downloading.")
        console.progress(0, of: 200)
        console.progress(1, of: 200)
        console.progress(100, of: 200)
        console.progress(200, of: 200)
        console.line("Updated.")
        let empty = String(repeating: "-", count: 30)
        let half = String(repeating: "#", count: 15) + String(repeating: "-", count: 15)
        let full = String(repeating: "#", count: 30)
        #expect(screen.text == "Downloading.\n\r[\(empty)] 0%\r[\(half)] 50%\r[\(full)] 100%\nUpdated.\n")
    }

    @Test func endsAHalfDrawnBarBeforeTheNextLineOrWarning() {
        let console = console(showsProgress: true)
        console.progress(50, of: 200)
        console.line("The download stopped. Trying again in 5 seconds.")
        console.progress(50, of: 200)
        console.warning("Warning: something.")
        #expect(screen.text.hasSuffix("25%\nThe download stopped. Trying again in 5 seconds.\n\r[#######-----------------------] 25%\n"))
        #expect(screen.warnings == "Warning: something.\n")
    }

    @Test func drawsNoBarWhenTheOutputIsNotATerminal() {
        let console = console(showsProgress: false)
        console.line("Downloading.")
        console.progress(100, of: 200)
        console.progress(200, of: 200)
        console.line("Updated.")
        #expect(screen.text == "Downloading.\nUpdated.\n")
        #expect(screen.warnings.isEmpty)
    }
}
