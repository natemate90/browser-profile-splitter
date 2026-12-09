import Foundation
import Testing
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct RemoveCommandTests {
    let terminal: CommandLineScene
    let work: ProfileName
    let clientA: ProfileName
    let before: [String]

    init() throws {
        terminal = try CommandLineScene()
        let scene = terminal.scene
        work = try scene.name("Work")
        clientA = try scene.name("Client A")
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try scene.makeProfileAsTheBashInstallerDid("Client A")
        try scene.makeMaster()
        try scene.makeBrave(at: scene.locations.retiredCopies.appendingPathComponent("Brave Work 20300101-120000.app"),
                            version: "157.1.99.1")
        try scene.write("Work\n", to: scene.locations.base.appendingPathComponent("router/order"))
        try scene.write("mine\n", to: scene.locations.base.appendingPathComponent("my-notes.txt"))
        let launchers = scene.locations.launchers
        try scene.makeLauncher(at: launchers.appendingPathComponent("Brave Link Router.app"),
                               identifier: "local.brave-profiles.link-router", name: nil)
        try scene.makeLauncher(at: launchers.appendingPathComponent("Brave Lab (old shortcut).app"),
                               identifier: "local.brave-profile.Profile-1", name: nil)
        try scene.makeLauncher(at: launchers.appendingPathComponent("Brave Personal.app"),
                               identifier: "com.example.other", name: "Personal")
        try scene.write("other\n", to: launchers.appendingPathComponent("Other.app/marker"))
        try scene.write("regular bookmarks\n", to: scene.locations.home.appendingPathComponent(
            "Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks"))
        try scene.write("outside\n", to: scene.outside.appendingPathComponent("keep-me"))
        terminal.isAtTerminal = true
        before = scene.everyPathButTheLog()
    }

    private var scene: ProfileScene { terminal.scene }
    private var locations: Locations { terminal.locations }
    private var unchanged: Bool { scene.everyPathButTheLog() == before && bookmarksKept(work) && bookmarksKept(clientA) }

    private func remove(_ arguments: String..., typing answers: [String] = []) -> Int32 {
        terminal.run(["profile", "remove"] + arguments, typing: answers)
    }

    private func bookmarksKept(_ profile: ProfileName) -> Bool {
        scene.text(of: scene.bookmarks(of: profile)) == "bookmarks of \(profile.text)\n"
    }

    private var foreignItemsKept: Bool {
        let launchers = locations.launchers
        return scene.exists(launchers.appendingPathComponent("Brave Lab (old shortcut).app/Contents/Info.plist"))
            && scene.exists(launchers.appendingPathComponent("Brave Personal.app/Contents/Resources/profile-name"))
            && scene.exists(launchers.appendingPathComponent("Other.app/marker"))
            && scene.exists(locations.base.appendingPathComponent("my-notes.txt"))
            && scene.exists(locations.home.appendingPathComponent(
                "Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks"))
    }

    private func namesHoldingWork(in folder: URL) -> [String] {
        scene.names(in: folder).filter { $0.contains("Work") }
    }

    @Test func aRenamedLauncherIsFoundByItsProfileName() throws {
        defer { terminal.remove() }
        let office = locations.launchers.appendingPathComponent("Office.app")
        try FileManager.default.moveItem(at: locations.launcher(of: work), to: office)
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(!scene.exists(office))
        #expect(Files.isFolder(locations.launcher(of: clientA)))
        #expect(foreignItemsKept)
    }

    @Test func aDryRunListsAndChangesNothing() throws {
        defer { terminal.remove() }
        #expect(remove("Work", "--dry-run") == 0)
        #expect(unchanged)
        #expect(terminal.printed("  \(locations.launcher(of: work).path)"))
        #expect(!terminal.standardOutput.contains("Client A"))
        #expect(terminal.lines.suffix(2) == ["Dry run. Nothing was changed.", ""])
        #expect(terminal.standardError.isEmpty && !scene.exists(locations.launcherLog))
    }

    @Test func aDryRunWithDeleteDataListsTheDataFolderAndChangesNothing() throws {
        defer { terminal.remove() }
        #expect(remove("Work", "--dry-run", "--delete-data", "--yes") == 0)
        #expect(unchanged)
        #expect(terminal.printed("  \(locations.data(of: work).path)"))
        #expect(terminal.standardError.isEmpty)
    }

    @Test func removesOneProfileAndKeepsItsData() throws {
        defer { terminal.remove() }
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(!scene.exists(locations.launcher(of: work)))
        #expect(!scene.exists(locations.appCopy(of: work)))
        #expect([locations.icons, locations.logos, locations.retiredCopies, locations.notices].allSatisfy {
            namesHoldingWork(in: $0).isEmpty
        })
        #expect(bookmarksKept(work))
        #expect(scene.text(of: LauncherApp(app: locations.launcher(of: clientA)).nameFile) == "Client A")
        #expect(Files.isFolder(locations.appCopy(of: clientA)) && scene.exists(locations.icon(of: clientA))
            && scene.exists(locations.logo(of: clientA)) && scene.exists(locations.notice("restart-Client A")))
        #expect(bookmarksKept(clientA))
        #expect(Files.isFolder(locations.masterApp))
        #expect(scene.exists(locations.launchers.appendingPathComponent("Brave Link Router.app")))
        #expect(terminal.printed("Kept the profile data. It holds logins, history and bookmarks:"))
        #expect(terminal.lines.suffix(2) == ["Done.", ""])
    }

    @Test func removedItemsGoToTheTrashAndTheRunSaysWhereEachOneIsNow() throws {
        defer { terminal.remove() }
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(scene.names(in: scene.trash) == [
            "2 Brave Work.app", "2 Work.png", "Brave Work 20300101-120000.app", "Brave Work.app", "Work.colour",
            "Work.png", "restart-Work",
        ])
        #expect(terminal.printed("Moved to the Trash: \(locations.appCopy(of: work).path)"))
        #expect(terminal.printed("  It is now: \(scene.trash.path)/2 Brave Work.app"))
        #expect(terminal.count(ofLinesHolding: "Deleted for good") == 0)
    }

    @Test func deleteDataWithAWrongWordChangesNothing() throws {
        defer { terminal.remove() }
        #expect(remove("Work", "--delete-data", typing: ["yes", "no"]) == 1)
        #expect(unchanged)
        #expect(terminal.stopped(because: "you did not type delete. Nothing was changed. "
            + "Run it without --delete-data to keep the data."))
    }

    @Test func deleteDataWithTheWordDeleteMovesTheDataToTheTrash() throws {
        defer { terminal.remove() }
        #expect(remove("Work", "--delete-data", typing: ["yes", "delete"]) == 0)
        #expect(!scene.exists(locations.data(of: work)))
        let inTrash = try #require(scene.namesInTrash(startingWith: "Work").first)
        #expect(scene.text(of: scene.trash.appendingPathComponent(inTrash + "/Default/Bookmarks")) == "bookmarks of Work\n")
        #expect(bookmarksKept(clientA))
        #expect(terminal.count(ofLinesHolding: "  Work  ") == 1)
    }

    @Test func refusesWhileTheProfileIsRunning() throws {
        defer { terminal.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        #expect(remove("Work", typing: ["yes"]) == 1)
        #expect(terminal.printed("  Brave Work is running. Quit it first."))
        #expect(unchanged)
        #expect(terminal.questionsAsked == 0)
    }

    @Test func refusesWhileAnotherProcessRunsFromTheAppCopy() throws {
        defer { terminal.remove() }
        scene.apps.inUseByOtherProcesses = [locations.appCopy(of: work)]
        #expect(remove("Work", typing: ["yes"]) == 1)
        #expect(terminal.printed("  Brave Work is running. Quit it first."))
        #expect(unchanged)
    }

    @Test func aNameInAnotherSpellingIsNotThatProfile() throws {
        defer { terminal.remove() }
        #expect(remove("work", "--delete-data", typing: ["yes", "delete"]) == 1)
        #expect(terminal.stopped(because: "no profile named \"work\" was found."))
        #expect(unchanged)
    }

    @Test func anUnknownOrBadNameStopsTheRun() throws {
        defer { terminal.remove() }
        #expect(remove("Lab", typing: ["yes"]) == 1)
        #expect(terminal.stopped(because: "no profile named \"Lab\" was found."))
        #expect(remove("../Work", typing: ["yes"]) == 2)
        #expect(remove("", typing: ["yes"]) == 2)
        #expect(remove("Personal", typing: ["yes"]) == 0)
        #expect(terminal.printed("  \(locations.launchers.path)/Brave Personal.app (not a launcher made by the installer)"))
        #expect(terminal.lines.suffix(2) == ["There is nothing to remove.", ""])
        #expect(unchanged)
    }

    @Test(arguments: [["y"], ["Yes"], ["yes please"], [""], []])
    func anythingButTheTypedWordYesChangesNothing(_ answers: [String]) throws {
        defer { terminal.remove() }
        #expect(remove("Work", typing: answers) == 1)
        #expect(terminal.stopped(because: "you did not type yes. Nothing was changed."))
        #expect(unchanged)
    }

    @Test func withoutATerminalNothingIsRemoved() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(remove("Work", "--delete-data", typing: ["yes", "delete"]) == 1)
        #expect(terminal.printed("There is no terminal to ask at."))
        #expect(unchanged)
    }

    @Test func withYesTheAppsAreRemovedWithoutAQuestionAndTheDataIsKept() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(remove("Work", "--yes") == 0)
        #expect(!scene.exists(locations.launcher(of: work)) && !scene.exists(locations.appCopy(of: work)))
        #expect(bookmarksKept(work))
        #expect(terminal.standardError.isEmpty)
    }

    @Test func noCommandLineDeletesDataWithoutTheTypedWordDelete() throws {
        defer { terminal.remove() }
        let switches = ["--delete-data", "--yes", "--dry-run"]
        let everyChoice = (0..<8).map { bits in switches.enumerated().filter { bits >> $0.offset & 1 == 1 }.map(\.element) }
        let typedWithoutTheWord = [[], ["yes"], ["yes", "yes"], ["yes", "Delete"], ["yes", "y"], ["yes", ""], ["delete"],
                                   ["DELETE", "DELETE"], ["yes", "delete it"]]
        for atTerminal in [true, false] {
            for choice in everyChoice {
                for typed in typedWithoutTheWord where !(choice.contains("--yes") && typed.first == "delete") {
                    terminal.isAtTerminal = atTerminal
                    _ = terminal.run(["profile", "remove", "Work"] + choice, typing: typed)
                    #expect(bookmarksKept(work), "data was deleted by \(choice) with \(typed) typed")
                    #expect(scene.names(in: scene.trash).allSatisfy { $0 != "Work" })
                }
            }
        }
        #expect(bookmarksKept(clientA))
    }

    @Test func onlyTheTypedWordDeleteAtATerminalDeletesTheData() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = false
        #expect(remove("Work", "--delete-data", "--yes", typing: ["delete"]) == 1)
        #expect(terminal.printed("There is no terminal to ask at."))
        #expect(unchanged)
        terminal.isAtTerminal = true
        #expect(remove("Work", "--delete-data", "--yes", typing: ["delete"]) == 0)
        #expect(!scene.exists(locations.data(of: work)))
        #expect(scene.names(in: scene.trash).contains("Work"))
        #expect(terminal.questionsAsked == 1)
    }

    @Test func whenTheTrashDoesNotTakeAnItemItIsDeletedForGood() throws {
        defer { terminal.remove() }
        try FileManager.default.removeItem(at: scene.trash)
        try scene.write("not a folder", to: scene.trash)
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(!scene.exists(locations.appCopy(of: work)))
        #expect(terminal.printed("Deleted for good, the Trash did not take it: \(locations.appCopy(of: work).path)"))
        #expect(bookmarksKept(work))
    }

    @Test func anItemThatCannotBeRemovedIsNamedAndTheRunEndsWithAFailingExit() throws {
        defer { terminal.remove() }
        try scene.setPermissions(0o500, of: locations.icons)
        defer { try? scene.setPermissions(0o700, of: locations.icons) }
        #expect(remove("Work", typing: ["yes"]) == 1)
        #expect(terminal.printed("Could not remove: \(locations.icon(of: work).path)"))
        #expect(terminal.printed("Could not remove: \(locations.colour(of: work).path)"))
        #expect(terminal.stopped(because: "2 item(s) could not be removed. See the lines above."))
        #expect(!scene.exists(locations.appCopy(of: work)) && scene.exists(locations.icon(of: work)))
        #expect(!terminal.printed("Done."))
        #expect(scene.log.contains("Could not remove: \(locations.icon(of: work).path)"))
    }

    @Test func linksPlantedWhereFoldersAreExpectedAreLeftAlone() throws {
        defer { terminal.remove() }
        let files = FileManager.default
        try files.removeItem(at: locations.data(of: work))
        try files.removeItem(at: locations.launcher(of: work))
        try scene.write("outside data\n", to: scene.outside.appendingPathComponent("data/Default/Bookmarks"))
        try scene.makeLauncher(at: scene.outside.appendingPathComponent("Brave Work.app"),
                               identifier: "local.brave-profile.Work", name: "Work")
        try files.createSymbolicLink(at: locations.data(of: work), withDestinationURL: scene.outside.appendingPathComponent("data"))
        try files.createSymbolicLink(at: locations.launcher(of: work),
                                     withDestinationURL: scene.outside.appendingPathComponent("Brave Work.app"))
        #expect(remove("Work", "--delete-data", typing: ["yes", "delete"]) == 0)
        #expect(Files.existsEvenAsLink(locations.data(of: work)) && !Files.isFolderNotLink(locations.data(of: work)))
        #expect(scene.text(of: scene.outside.appendingPathComponent("data/Default/Bookmarks")) == "outside data\n")
        #expect(Files.existsEvenAsLink(locations.launcher(of: work)))
        #expect(scene.exists(scene.outside.appendingPathComponent("Brave Work.app/Contents/Resources/profile-name")))
        #expect(terminal.printed("  \(locations.data(of: work).path) (a link, not yours, or not a plain folder)"))
        #expect(terminal.printed("  \(locations.launcher(of: work).path) (not a launcher made by the installer)"))
        #expect(!scene.exists(locations.appCopy(of: work)))
        #expect(scene.text(of: scene.outside.appendingPathComponent("keep-me")) == "outside\n")
    }

    @Test func refusesWhenTheWholeFolderIsALink() throws {
        defer { terminal.remove() }
        let moved = scene.outside.appendingPathComponent("moved-base")
        try FileManager.default.moveItem(at: locations.base, to: moved)
        try FileManager.default.createSymbolicLink(at: locations.base, withDestinationURL: moved)
        let withLink = scene.everyPathButTheLog()
        #expect(remove("Work", "--delete-data", typing: ["yes", "delete"]) == 1)
        #expect(terminal.stopped(because: "\(locations.base.path) is a link or is not yours. Nothing was changed."))
        #expect(scene.everyPathButTheLog() == withLink)
    }

    @Test func refusesToRunAsRoot() throws {
        defer { terminal.remove() }
        scene.userID = 0
        #expect(remove("Work", "--delete-data", "--yes", typing: ["delete"]) == 1)
        #expect(terminal.stopped(because: "this must not run as root."))
        #expect(unchanged)
    }

    @Test func dataThatIsAllThatIsLeftOfAProfileIsKeptAndSaidSo() throws {
        defer { terminal.remove() }
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(remove("Work", typing: ["yes"]) == 0)
        #expect(terminal.lines.suffix(2) == ["There is nothing to remove.", ""])
        #expect(bookmarksKept(work))
    }
}
