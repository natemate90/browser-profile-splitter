import Foundation
import Testing
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UninstallCommandTests {
    let terminal: CommandLineScene
    let before: [String]

    init() throws {
        terminal = try CommandLineScene()
        try terminal.scene.makeEverythingAsTheBashScriptsDid()
        terminal.mac.appsOpeningWebLinks = ["http": terminal.scene.otherBrowser, "https": terminal.scene.otherBrowser]
        terminal.mac.jobIsLoaded = true
        terminal.isAtTerminal = true
        before = terminal.scene.everyPathButTheLog()
    }

    private var scene: ProfileScene { terminal.scene }
    private var mac: FakeLaunchdAndRouter { terminal.mac }
    private var locations: Locations { terminal.locations }
    private var base: String { locations.base.path }
    private var launchers: String { locations.launchers.path }

    private var unchanged: Bool {
        scene.everyPathButTheLog() == before && scene.bookmarksAreKept(of: "Work")
            && scene.bookmarksAreKept(of: "Client A") && mac.calls.isEmpty && mac.quitRequests == 0
    }

    private func uninstall(_ arguments: String..., typing answers: [String] = []) -> Int32 {
        terminal.run(["uninstall"] + arguments, typing: answers)
    }

    @Test func understandsItsOptionsAndRefusesAnythingElse() {
        defer { terminal.remove() }
        #expect(Command(arguments: ["uninstall"]) == .uninstall(deleteData: false, dryRun: false, assumeYes: false))
        #expect(Command(arguments: ["uninstall", "--delete-data", "--dry-run", "--yes"])
            == .uninstall(deleteData: true, dryRun: true, assumeYes: true))
        #expect(Command(arguments: ["uninstall", "--help"]) == .help)
        #expect(Command(arguments: ["uninstall", "Work"]) == nil)
        #expect(Command(arguments: ["uninstall", "--profile", "Work"]) == nil)
        #expect(uninstall("--force") == 2 && unchanged)
    }

    @Test func aDryRunListsEverythingAndChangesNothing() {
        defer { terminal.remove() }
        #expect(uninstall("--dry-run") == 0)
        #expect(terminal.printed("Dry run. Nothing was changed.") && unchanged)
        #expect(terminal.printed("  \(launchers)/Brave Work.app"))
        #expect(terminal.printed("  \(base)/master.noindex"))
        #expect(terminal.printed("  \(launchers)/Brave Link Router.app"))
        #expect(terminal.printed("  \(locations.updateAgent.path)"))
        #expect(terminal.printed("  \(base)/brave-profile-update.sh") && terminal.printed("  \(base)/tmp.noindex"))
        #expect(terminal.printed("  \(base)/notices") && terminal.printed("  \(base)/update-status"))
        #expect(terminal.printed("  Profile data of Work, with its logins, history and bookmarks: \(base)/data/Work"))
        #expect(terminal.printed("  \(launchers)/Brave Lab (old shortcut).app (not a launcher made by the installer)"))
        #expect(terminal.printed("  \(base)/my-notes.txt (not made by this tool)"))
        #expect(terminal.questionsAsked == 0)
    }

    @Test func aDryRunWithDeleteDataNamesTheDataFoldersForRemoval() {
        defer { terminal.remove() }
        #expect(uninstall("--dry-run", "--delete-data") == 0)
        #expect(terminal.printed("  \(base)/data/Client A") && unchanged)
    }

    @Test func aFullRunKeepsTheDataAndRemovesTheRest() {
        defer { terminal.remove() }
        #expect(uninstall(typing: ["yes"]) == 0)
        #expect(scene.everythingOfOursIsGone && scene.strangersAreKept)
        #expect(scene.bookmarksAreKept(of: "Work") && scene.bookmarksAreKept(of: "Client A"))
        #expect(terminal.printed("  \(base)/data/Client A"))
        #expect(mac.launchctlActions.first == "bootout" && !mac.jobIsLoaded)
        #expect(["Brave Work.app", "master.noindex"].allSatisfy(scene.names(in: scene.trash).contains))
        #expect(terminal.printed("  The link settings and the click log: \(locations.router.path)"))
        #expect(scene.text(of: locations.router.appendingPathComponent("order")) == "Work\n")
        #expect(terminal.printed("Deleted: \(locations.updateAgent.path)"))
        #expect(terminal.printed("Deleted: \(locations.routerApp.path)"))
        #expect(terminal.printed("Stopping the daily update run."))
        #expect(terminal.printed("Moved to the Trash: \(base)/apps.noindex"))
        #expect(terminal.count(ofLinesHolding: "Deleted for good, the Trash did not take it") == 0)
        #expect(terminal.printed("Done."))
    }

    @Test func removesTheSwiftMadePiecesAsWell() throws {
        defer { terminal.remove() }
        try scene.makeTheSwiftMadePieces()
        #expect(uninstall(typing: ["yes"]) == 0)
        #expect(scene.everythingOfOursIsGone && scene.strangersAreKept && scene.bookmarksAreKept(of: "Personal 2"))
        #expect(terminal.printed("Moved to the Trash: \(launchers)/Brave Personal 2.app"))
    }

    @Test func aRenamedLauncherIsRemovedToo() throws {
        defer { terminal.remove() }
        let office = locations.launchers.appendingPathComponent("Office.app")
        try FileManager.default.moveItem(at: locations.launcher(of: try scene.name("Work")), to: office)
        #expect(uninstall(typing: ["yes"]) == 0)
        #expect(!scene.exists(office) && scene.strangersAreKept && scene.bookmarksAreKept(of: "Work"))
    }

    @Test func withoutATerminalNothingIsChanged() {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(uninstall() == 1)
        #expect(terminal.printed("There is no terminal to ask at.") && unchanged)
    }

    @Test(arguments: [["no"], ["YES"], []])
    func anythingButATypedYesStopsIt(_ answers: [String]) {
        defer { terminal.remove() }
        #expect(uninstall(typing: answers) == 1)
        #expect(terminal.stopped(because: "you did not type yes. Nothing was changed.") && unchanged)
    }

    @Test func yesAsAnOptionSkipsOnlyTheFirstQuestion() {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(uninstall("--yes") == 0)
        #expect(scene.everythingOfOursIsGone && scene.bookmarksAreKept(of: "Work"))
    }

    @Test(arguments: [["yes", "no"], ["yes"], ["yes", "yes"], ["yes", "Delete"]])
    func deleteDataNeedsTheTypedWordDelete(_ answers: [String]) {
        defer { terminal.remove() }
        #expect(uninstall("--delete-data", typing: answers) == 1)
        #expect(terminal.lines.contains { $0.hasPrefix("  Work  ") && $0.hasSuffix("  \(base)/data/Work") })
        #expect(terminal.lines.contains { $0.hasPrefix("  Client A  ") && $0.hasSuffix("  \(base)/data/Client A") })
        #expect(terminal.stopped(because: "you did not type delete. Nothing was changed. "
            + "Run it without --delete-data to keep the data."))
        #expect(unchanged)
    }

    @Test func noCommandLineDeletesDataWithoutTheTypedWordDelete() {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(uninstall("--delete-data", "--yes") == 1)
        #expect(unchanged)
    }

    @Test func deleteDataWithTheWordDeleteMovesTheDataToTheTrash() {
        defer { terminal.remove() }
        #expect(uninstall("--delete-data", typing: ["yes", "delete"]) == 0)
        #expect(scene.everythingOfOursIsGone && scene.strangersAreKept)
        #expect(!scene.exists(locations.profileData))
        #expect(scene.text(of: scene.trash.appendingPathComponent("Client A/Default/Bookmarks"))
            == "bookmarks of Client A\n")
        #expect(scene.exists(scene.unknownFile))
    }

    @Test func whatTheTrashDoesNotTakeIsDeletedForGood() throws {
        defer { terminal.remove() }
        try FileManager.default.removeItem(at: scene.trash)
        #expect(uninstall(typing: ["yes"]) == 0)
        #expect(scene.everythingOfOursIsGone && scene.bookmarksAreKept(of: "Work"))
        #expect(terminal.printed("Deleted for good, the Trash did not take it: \(base)/apps.noindex"))
    }

    @Test func linksPlantedWhereFoldersAreExpectedAreLeftAlone() throws {
        defer { terminal.remove() }
        let files = FileManager.default
        let clientA = try scene.name("Client A")
        let outside = scene.outside
        try files.moveItem(at: locations.appCopies, to: outside.appendingPathComponent("apps"))
        try files.createSymbolicLink(at: locations.appCopies, withDestinationURL: outside.appendingPathComponent("apps"))
        try files.moveItem(at: locations.data(of: clientA), to: outside.appendingPathComponent("data"))
        try files.createSymbolicLink(at: locations.data(of: clientA), withDestinationURL: outside.appendingPathComponent("data"))
        try files.moveItem(at: locations.launcher(of: clientA), to: outside.appendingPathComponent("Brave Client A.app"))
        try files.createSymbolicLink(at: locations.launcher(of: clientA),
                                     withDestinationURL: outside.appendingPathComponent("Brave Client A.app"))
        #expect(uninstall("--delete-data", typing: ["yes", "delete"]) == 0)
        #expect(Files.existsEvenAsLink(locations.appCopies) && !Files.isFolderNotLink(locations.appCopies))
        #expect(Files.isFolder(outside.appendingPathComponent("apps/Brave Work.app")))
        #expect(Files.existsEvenAsLink(locations.data(of: clientA)))
        #expect(scene.text(of: outside.appendingPathComponent("data/Default/Bookmarks")) == "bookmarks of Client A\n")
        #expect(Files.existsEvenAsLink(locations.launcher(of: clientA)))
        #expect(Files.isFile(outside.appendingPathComponent("Brave Client A.app/Contents/Resources/profile-name")))
        #expect(terminal.printed("  \(base)/apps.noindex (a link, not yours, or not a plain folder)"))
        #expect(!scene.exists(locations.data(of: try scene.name("Work"))))
        #expect(scene.exists(outside.appendingPathComponent("keep-me")))
        #expect(!scene.names(in: scene.trash).contains("Client A"))
    }

    @Test func aLinkInPlaceOfTheWholeFolderStopsIt() throws {
        defer { terminal.remove() }
        let moved = scene.outside.appendingPathComponent("BraveProfiles")
        try FileManager.default.moveItem(at: locations.base, to: moved)
        try FileManager.default.createSymbolicLink(at: locations.base, withDestinationURL: moved)
        let withLink = scene.everyPathButTheLog()
        #expect(uninstall(typing: ["yes"]) == 1)
        #expect(terminal.stopped(because: "\(base) is a link or is not yours. Nothing was changed."))
        #expect(scene.everyPathButTheLog() == withLink && mac.calls.isEmpty)
    }

    @Test func aRunningProfileStopsIt() throws {
        defer { terminal.remove() }
        scene.apps.running = [locations.appCopy(of: try scene.name("Client A"))]
        #expect(uninstall(typing: ["yes"]) == 1)
        #expect(terminal.printed("  Brave Client A is running. Quit it first."))
        #expect(terminal.count(ofLinesHolding: "Brave Work is running") == 0)
        #expect(terminal.stopped(because: "see the list above. Nothing was changed.") && unchanged)
        #expect(terminal.questionsAsked == 0)
    }

    @Test func aRunningRouterIsQuitAndRemoved() {
        defer { terminal.remove() }
        mac.routerIsRunning = true
        #expect(uninstall("--yes") == 0)
        #expect(mac.quitRequests == 1 && scene.everythingOfOursIsGone)
        #expect(terminal.printed("Quitting and removing the link router."))
    }

    @Test func anUpdateRunInProgressStopsIt() throws {
        defer { terminal.remove() }
        let held = try #require(try UpdaterRunLock.take(at: locations.updateRunLock))
        defer { held.release() }
        #expect(uninstall(typing: ["yes"]) == 1)
        #expect(terminal.printed("  An update run is in progress. Wait until it has finished.") && unchanged)
    }

    @Test func theRouterAsDefaultBrowserStopsIt() {
        defer { terminal.remove() }
        mac.appsOpeningWebLinks = ["http": locations.routerApp, "https": locations.routerApp]
        #expect(uninstall(typing: ["yes"]) == 1)
        #expect(terminal.count(ofLinesHolding: "Brave Link Router is still the default browser.") == 1 && unchanged)
    }

    @Test(arguments: [["yes", "no"], ["yes"]])
    func anUnreadableDefaultBrowserMustBeConfirmed(_ answers: [String]) {
        defer { terminal.remove() }
        mac.appsOpeningWebLinks = [:]
        #expect(uninstall(typing: answers) == 1)
        #expect(terminal.printed("  It could not be read. You are asked to confirm it before the router is removed."))
        #expect(terminal.printed("\"Default web browser\" must name a browser other than Brave Link Router."))
        #expect(terminal.stopped(because: "the default browser was not confirmed. Nothing was changed.") && unchanged)
    }

    @Test func anUnreadableDefaultBrowserThatIsConfirmedLetsItRun() {
        defer { terminal.remove() }
        mac.appsOpeningWebLinks = [:]
        #expect(uninstall(typing: ["yes", "yes"]) == 0)
        #expect(scene.everythingOfOursIsGone)
    }

    @Test func yesAsAnOptionNeverConfirmsTheDefaultBrowser() {
        defer { terminal.remove() }
        mac.appsOpeningWebLinks = [:]
        terminal.isAtTerminal = false
        #expect(uninstall("--yes") == 1)
        #expect(unchanged)
    }

    @Test func withoutARouterTheDefaultBrowserIsNotAsked() throws {
        defer { terminal.remove() }
        try FileManager.default.removeItem(at: locations.routerApp)
        mac.appsOpeningWebLinks = [:]
        #expect(uninstall(typing: ["yes"]) == 0)
        #expect(terminal.questionsAsked == 1 && scene.everythingOfOursIsGone)
    }

    @Test func aRouterThatCannotBeRemovedMakesTheRunFailAfterTheRestIsGone() {
        defer { terminal.remove() }
        mac.routerIsRunning = true
        mac.routerRefusesToQuit = true
        #expect(uninstall(typing: ["yes"]) == 1)
        #expect(terminal.count(ofLinesHolding: "The link router could not be removed: the router is still running") == 1)
        #expect(terminal.printed("Could not delete: \(locations.routerApp.path)"))
        #expect(terminal.stopped(because: "2 item(s) could not be removed. See the lines above."))
        #expect(!scene.exists(locations.appCopies) && scene.exists(locations.routerApp))
    }
}
