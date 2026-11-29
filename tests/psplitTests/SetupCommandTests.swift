import Foundation
import Testing
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct SetupCommandWordsTests {
    @Test func understandsTheNewCommands() {
        #expect(Command(arguments: ["updates", "on"]) == .updates(.on))
        #expect(Command(arguments: ["updates", "off"]) == .updates(.off))
        #expect(Command(arguments: ["updates", "status"]) == .updates(.status))
        #expect(Command(arguments: ["router", "on"]) == .router(.on))
        #expect(Command(arguments: ["router", "off"]) == .router(.off))
        #expect(Command(arguments: ["profile", "renew"]) == .profile(.renew))
        #expect(Command(arguments: ["updates", "--help"]) == .help && Command(arguments: ["router", "-h"]) == .help)
    }

    @Test(arguments: [
        (["updates"], "\"updates\" needs one of these after it: on, off, status."),
        (["updates", "start"], "\"start\" cannot follow \"updates\". Use one of these: on, off, status."),
        (["updates", "on", "now"], "\"now\" is one word too many."),
        (["updates", "on", "--yes"], "\"--yes\" is not an option here."),
        (["router"], "\"router\" needs one of these after it: on, off."),
        (["router", "status"], "\"status\" cannot follow \"router\". Use one of these: on, off."),
        (["profile", "renew", "Work"], "\"Work\" is one word too many."),
        (["update", "on"], "\"on\" is one word too many."),
    ])
    func aUsageProblemNamesTheWordThatIsWrong(_ arguments: [String], _ message: String) {
        #expect(throws: UsageProblem(message)) { try Command.parsed(arguments) }
    }

    @Test func theHelpTextNamesEveryNewForm() {
        for form in ["psplit updates on | off | status", "psplit router on | off", "psplit profile renew",
                     "psplit uninstall [--delete-data] [--dry-run] [--yes]", "[--use-existing-data]"] {
            #expect(Command.usage.contains(form))
        }
        #expect(Command.helpText.contains(Command.usage))
    }

    @Test func theProgramsNextToPsplitAreFoundByTheirBuiltNames() {
        let programs = BuiltPrograms(psplit: URL(fileURLWithPath: "/somewhere/bin/psplit"))
        #expect(programs.launcher.path == "/somewhere/bin/Launcher")
        #expect(programs.linkRouter.path == "/somewhere/bin/LinkRouter")
    }
}

@Suite struct UpdatesCommandTests {
    let terminal: CommandLineScene

    init() throws {
        terminal = try CommandLineScene()
        try terminal.scene.makeBuiltPrograms()
    }

    private var scene: ProfileScene { terminal.scene }
    private var mac: FakeMac { terminal.mac }
    private var locations: Locations { terminal.locations }

    @Test func onInstallsTheProgramsRenewsTheLaunchersAndLoadsTheJob() throws {
        defer { terminal.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeUpdateJobAsTheBashInstallerDid()
        mac.jobIsLoaded = true
        #expect(terminal.run("updates", "on") == 0)
        #expect(terminal.lines == [
            "Installed: \(locations.installedPsplit.path)",
            "Installed: \(locations.installedLauncher.path)",
            "Gave the new Launcher program to: \(locations.launcher(of: try scene.name("Work")).path)",
            "Replaced the old daily run of brave-profile-update.sh and removed that script.",
            "Installed the daily run. It checks at 11:17 each day and at login.",
            "macOS shows a \"background item added\" notice for psplit. That is expected.",
            "A first check is running now. Its result goes to \(locations.updateStatus.path)",
            "",
        ])
        #expect(mac.jobIsLoaded && mac.loadedFiles == [locations.updateAgent.path])
        #expect(scene.text(of: locations.installedPsplit) == "the psplit program")
        #expect(terminal.questionsAsked == 0)
    }

    @Test func onSaysWhyItStoppedWhenMacOSRefusesTheJob() {
        defer { terminal.remove() }
        mac.refusesToLoad = true
        #expect(terminal.run("updates", "on") == 1)
        #expect(terminal.standardError.hasPrefix("Stopped: macOS refused to load the daily run."))
    }

    @Test func offStopsTheJobAndSaysWhatIsKept() throws {
        defer { terminal.remove() }
        try scene.makeMaster()
        #expect(terminal.run("updates", "on") == 0)
        terminal.forgetWhatWasPrinted()
        #expect(terminal.run("updates", "off") == 0)
        #expect(terminal.lines == [
            "Stopped the daily run.",
            "Removed the daily run, the installed programs and the status file.",
            "Kept: the master in \(locations.master.path) and the log \(locations.updateLog.path)",
            "Profiles keep using the master until you delete that folder by hand.",
            "",
        ])
        #expect(!scene.exists(locations.programs) && !scene.exists(locations.updateAgent))
        #expect(Files.isFolder(locations.masterApp))
        terminal.forgetWhatWasPrinted()
        #expect(terminal.run("updates", "off") == 0)
        #expect(terminal.printed("The daily run was not loaded."))
    }

    @Test func statusSaysOffBeforeAnythingIsSetUp() {
        defer { terminal.remove() }
        #expect(terminal.run("updates", "status") == 0)
        #expect(terminal.lines == ["Daily run: off", "Last check: never", "Last success: never",
                                   "Latest Brave: not known yet", "Master: none yet", ""])
        #expect(mac.launchctlActions == ["print"])
    }

    @Test func statusNamesAWorkingBashJobAndTheLastCheck() throws {
        defer { terminal.remove() }
        try scene.makeUpdateJobAsTheBashInstallerDid()
        try scene.makeMaster()
        mac.jobIsLoaded = true
        let status = UpdateStatus(text: "").recording(.ok, "Nothing to do.", at: Date(timeIntervalSince1970: 1_900_000_000),
                                                      latestVersion: "1.101.5", masterVersion: "159.1.101.5")
        #expect(status.replace(locations.updateStatus))
        let time = Timestamp.readable(Date(timeIntervalSince1970: 1_900_000_000))
        #expect(terminal.run("updates", "status") == 0)
        #expect(terminal.lines == [
            "Daily run: on, still run by the old script brave-profile-update.sh",
            "Last check: \(time), succeeded. Nothing to do.",
            "Last success: \(time)",
            "Latest Brave: 1.101.5",
            "Master: 159.1.101.5",
            "",
        ])
        #expect(scene.exists(locations.bashUpdater))
    }

    @Test func statusSaysOnAfterTurningOnAndShowsAFailedCheck() throws {
        defer { terminal.remove() }
        #expect(terminal.run("updates", "on") == 0)
        let status = UpdateStatus(text: "").recording(.failed, "check failed: size.", at: scene.now,
                                                      latestVersion: "1.101.5", masterVersion: "")
        #expect(status.replace(locations.updateStatus))
        terminal.forgetWhatWasPrinted()
        #expect(terminal.run("updates", "status") == 0)
        #expect(terminal.printed("Daily run: on"))
        #expect(terminal.printed("Last check: \(Timestamp.readable(scene.now)), failed: check failed: size."))
        #expect(terminal.printed("Last success: never"))
    }
}

@Suite struct ProfileRenewCommandTests {
    @Test func givesEveryLauncherTheLauncherNextToPsplit() throws {
        let terminal = try CommandLineScene()
        defer { terminal.remove() }
        let scene = terminal.scene
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeStrangers()
        let launcher = scene.locations.launcher(of: try scene.name("Work"))
        #expect(terminal.run("profile", "renew") == 0)
        #expect(terminal.lines == [
            "Gave the new Launcher program to: \(launcher.path)",
            "Left alone, not a launcher made by the installer: \(scene.oldShortcut.path)",
            "Left alone, not a launcher made by the installer: \(scene.appWithAnotherIdentifier.path)",
            "Done.",
            "",
        ])
        #expect(scene.text(of: launcher.appendingPathComponent("Contents/MacOS/launch")) == "the launcher program")
        #expect(scene.log.contains("Renewing the launchers finished."))
        #expect(terminal.mac.calls.isEmpty)
    }

    @Test func saysSoWhenThereIsNoLauncher() throws {
        let terminal = try CommandLineScene()
        defer { terminal.remove() }
        #expect(terminal.run("profile", "renew") == 0)
        #expect(terminal.printed("There is no launcher to renew."))
    }
}

@Suite struct RouterCommandTests {
    let terminal: CommandLineScene

    init() throws {
        terminal = try CommandLineScene()
        try terminal.scene.makeBuiltPrograms()
        try terminal.scene.makeStrangers()
    }

    private var scene: ProfileScene { terminal.scene }
    private var mac: FakeMac { terminal.mac }
    private var locations: Locations { terminal.locations }
    private var program: URL { locations.routerApp.appendingPathComponent("Contents/MacOS/brave-link-router") }

    @Test func onInstallsTheAppAndSaysWhatIsLeftToDoByHand() {
        defer { terminal.remove() }
        #expect(terminal.run("router", "on") == 0)
        #expect(scene.text(of: program) == "the link router program")
        #expect(terminal.lines.first == "Done. The router is at: \(locations.routerApp.path)")
        #expect(terminal.printed("3. Choose \"Brave Link Router\" and confirm the dialog."))
        #expect(terminal.printed("   \(locations.router.path)/last-click"))
        #expect(terminal.count(ofLinesHolding: "Could not register") == 0)
    }

    @Test func onSaysWhenTheAppCouldNotBeRegistered() {
        defer { terminal.remove() }
        mac.refusesToRegister = true
        #expect(terminal.run("router", "on") == 0)
        #expect(terminal.lines.first == "Could not register the app. Open it once from Finder instead.")
    }

    @Test func onNamesAMissingProgram() throws {
        defer { terminal.remove() }
        try FileManager.default.removeItem(at: scene.builtLinkRouter)
        #expect(terminal.run("router", "on") == 1)
        #expect(terminal.stopped(because: "the LinkRouter program was not found at \(scene.builtLinkRouter.path)."))
    }

    @Test func offRemovesTheAppAndKeepsTheSettings() throws {
        defer { terminal.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        mac.appsOpeningWebLinks = ["http": scene.otherBrowser, "https": scene.otherBrowser]
        #expect(terminal.run("router", "off") == 0)
        #expect(terminal.lines == ["Removed \(locations.routerApp.path)",
                                   "Kept the settings and the click log: \(locations.router.path)", "Done.", ""])
        #expect(!scene.exists(locations.routerApp))
        #expect(scene.text(of: locations.router.appendingPathComponent("order")) == "Work\n")
        #expect(terminal.questionsAsked == 0)
    }

    @Test func offIsRefusedWhileTheRouterIsTheDefaultBrowser() throws {
        defer { terminal.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        mac.appsOpeningWebLinks = ["http": locations.routerApp, "https": locations.routerApp]
        #expect(terminal.run("router", "off") == 1)
        #expect(terminal.standardError.hasPrefix("Stopped: Brave Link Router is still the default browser."))
        #expect(scene.exists(program))
    }

    @Test func offAsksWhenTheDefaultBrowserCannotBeRead() throws {
        defer { terminal.remove() }
        try scene.makeRouterAsTheBashInstallerDid()
        #expect(terminal.run("router", "off") == 1)
        #expect(terminal.printed("There is no terminal to ask at.") && scene.exists(program))
        terminal.isAtTerminal = true
        #expect(terminal.run(["router", "off"], typing: ["no"]) == 1)
        #expect(scene.exists(program))
        #expect(terminal.run(["router", "off"], typing: ["yes"]) == 0)
        #expect(!scene.exists(locations.routerApp))
    }

    @Test func offSaysSoWhenThereIsNoRouter() {
        defer { terminal.remove() }
        #expect(terminal.run("router", "off") == 0)
        #expect(terminal.printed("No router app found at \(locations.routerApp.path)"))
        #expect(terminal.questionsAsked == 0)
    }
}

@Suite struct AddAroundExistingDataTests {
    let terminal: CommandLineScene
    let work: ProfileName

    init() throws {
        terminal = try CommandLineScene()
        work = try terminal.scene.name("Work")
        try terminal.scene.makeMaster()
    }

    private var scene: ProfileScene { terminal.scene }
    private var locations: Locations { terminal.locations }
    private var data: URL { locations.data(of: work) }

    @Test func understandsTheOption() {
        defer { terminal.remove() }
        #expect(Command(arguments: ["profile", "add", "Work", "--use-existing-data", "--yes"])
            == .profile(.add(name: work, colour: nil, label: nil, logo: nil, assumeYes: true, useExistingData: true)))
        #expect(Command(arguments: ["profile", "add", "Work", "--use-existing-data=yes"]) == nil)
    }

    @Test func removeThenAddAgainBringsTheKeptDataBack() throws {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "add", "Work", "--colour", "#3366CC", "--yes") == 0)
        try scene.write("bookmarks of Work\n", to: scene.bookmarks(of: work))
        #expect(terminal.run("profile", "remove", "Work", "--yes") == 0)
        terminal.forgetWhatWasPrinted()
        #expect(terminal.run("profile", "add", "Work", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "the data folder of \"Work\" still exists: \(data.path). "
            + "Add --use-existing-data to set the profile up around it, or choose another name. Nothing was changed."))
        #expect(scene.names(in: locations.launchers).isEmpty)
        terminal.forgetWhatWasPrinted()
        terminal.isAtTerminal = true
        #expect(terminal.run(["profile", "add", "Work", "--colour", "#3366CC", "--logo", "", "--label", "Work",
                              "--use-existing-data"], typing: ["yes"]) == 0)
        #expect(terminal.printed("  Data folder, EXISTING data is used and nothing in it is changed: \(data.path)"))
        #expect(terminal.count(ofLinesHolding: "new and empty") == 0)
        #expect(terminal.printed("Brave Work is set up around its existing data: \(data.path)"))
        #expect(terminal.count(ofLinesHolding: "sync chain") == 0)
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
        #expect(Files.isFolder(locations.launcher(of: work)) && Files.isFolder(locations.appCopy(of: work)))
    }

    @Test func theSummaryIsShownBeforeTheTypedYesAndAnythingElseChangesNothing() throws {
        defer { terminal.remove() }
        try scene.write("bookmarks of Work\n", to: scene.bookmarks(of: work))
        let before = scene.everyPathButTheLog()
        terminal.isAtTerminal = true
        #expect(terminal.run(["profile", "add", "Work", "--colour", "#3366CC", "--logo", "", "--label", "Work",
                              "--use-existing-data"], typing: ["no"]) == 1)
        #expect(terminal.printed("  Data folder, EXISTING data is used and nothing in it is changed: \(data.path)"))
        #expect(terminal.stopped(because: "you did not type yes. Nothing was changed."))
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func theOptionWithoutADataFolderIsRefused() {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "add", "Work", "--colour", "#3366CC", "--use-existing-data", "--yes") == 1)
        #expect(terminal.stopped(because: "the data folder of \"Work\" is missing, is a link or is not yours: "
            + "\(data.path). Nothing was set up."))
        #expect(!scene.exists(data) && scene.names(in: locations.launchers).isEmpty)
    }
}
