import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct DockTests {
    let scene: ProfileScene
    let profiles: Profiles
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        profiles = scene.profiles
        work = try scene.name("Work")
    }

    private var copy: URL { scene.locations.appCopy(of: work) }
    private var launcher: URL { scene.locations.launcher(of: work) }
    private var mail: DockTile { tileTheDockMade(for: URL(fileURLWithPath: "/System/Applications/Mail.app")) }
    private var notes: DockTile {
        tileTheDockMade(for: URL(fileURLWithPath: "/System/Applications/Notes.app"), addressIsAPath: true)
    }

    private func tileTheDockMade(for app: URL, addressIsAPath: Bool = false) -> DockTile {
        let address = URL(fileURLWithPath: app.path, isDirectory: true).absoluteString
        let file: NSDictionary = addressIsAPath
            ? ["_CFURLString": app.path, "_CFURLStringType": 0]
            : ["_CFURLString": address, "_CFURLStringType": 15]
        let data: NSDictionary = ["file-data": file, "file-label": app.deletingPathExtension().lastPathComponent,
                                  "book": Data([1, 2, 3]), "file-mod-date": 3_869_434_315]
        return DockTile(fields: ["GUID": 4_242, "tile-type": "file-tile", "tile-data": data])
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    @Test func aTileKnowsTheAppItOpensFromEitherFormOfAddress() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(tileTheDockMade(for: copy).opens(copy) && !tileTheDockMade(for: copy).opens(launcher))
        #expect(tileTheDockMade(for: copy, addressIsAPath: true).opens(copy))
        #expect(tileTheDockMade(for: copy).address?.hasSuffix("/apps.noindex/Brave%20Work.app/") == true)
        let spacer = DockTile(fields: ["tile-type": "spacer-tile"])
        #expect(spacer.address == nil && spacer.place == nil && !spacer.opens(copy))
    }

    @Test func aNewTileOpensTheAppAndHoldsOnlyItsTypeAndItsAddress() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let made = DockTile(opening: launcher)
        let address = "file://" + scene.locations.launchers.path + "/Brave%20Work.app/"
        let file: NSDictionary = ["_CFURLString": address, "_CFURLStringType": 15]
        let data: NSDictionary = ["file-data": file]
        #expect(made.opens(launcher) && !made.opens(copy))
        #expect(made == DockTile(fields: ["tile-type": "file-tile", "tile-data": data]))
    }

    @Test func aProfileWhoseAppCopyIsInTheDockSaysSo() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Personal")
        try scene.makeProfileAsTheBashInstallerDid("Work")
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false, false])
        scene.dock.tiles = [mail, tileTheDockMade(for: launcher), notes]
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false, false])
        scene.dock.tiles = [mail, tileTheDockMade(for: copy), notes]
        #expect(try profiles.list().map(\.name.text) == ["Personal", "Work"])
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false, true])
        scene.dock.tiles = [tileTheDockMade(for: copy, addressIsAPath: true)]
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false, true])
    }

    @Test func fixingPutsTheLauncherInThePlaceOfTheCopyAndLeavesEveryOtherTileAsItWas() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.dock.tiles = [mail, tileTheDockMade(for: copy), notes]
        try profiles.fixDockIcon(work)
        #expect(scene.dock.tiles == [mail, DockTile(opening: launcher), notes] && scene.dock.timesSaved == 1)
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false])
        let old = tileTheDockMade(for: copy).address ?? ""
        let new = DockTile(opening: launcher).address ?? ""
        #expect(!old.isEmpty && !new.isEmpty)
        #expect(scene.log.contains("Changing the Dock icon that opens \(old) into one that opens \(new)."))
        #expect(scene.log.contains("Fixing the Dock icon of \"Work\" finished."))
    }

    @Test func aDockThatAlreadyHasTheLauncherOnlyLosesTheTilesOfTheCopy() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let ofLauncher = tileTheDockMade(for: launcher)
        scene.dock.tiles = [tileTheDockMade(for: copy), mail, ofLauncher, tileTheDockMade(for: copy, addressIsAPath: true)]
        try profiles.fixDockIcon(work)
        #expect(scene.dock.tiles == [mail, ofLauncher] && scene.dock.timesSaved == 1)
        #expect(scene.log.contains("Removing the Dock icon that opens"))
        #expect(scene.log.contains("The Dock already has \(DockTile(opening: launcher).address ?? "")."))
    }

    @Test func twoTilesOfTheCopyBecomeOneTileOfTheLauncher() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.dock.tiles = [tileTheDockMade(for: copy), mail, tileTheDockMade(for: copy)]
        try profiles.fixDockIcon(work)
        #expect(scene.dock.tiles == [DockTile(opening: launcher), mail])
    }

    @Test func fixingIsRefusedWhenNoTileOpensTheCopy() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.dock.tiles = [mail, tileTheDockMade(for: launcher)]
        #expect(refusal { try profiles.fixDockIcon(work) } == "no Dock icon opens the app copy of \"Work\".")
        #expect(scene.dock.timesSaved == 0 && scene.dock.tiles == [mail, tileTheDockMade(for: launcher)])
        #expect(scene.log.contains("Fixing the Dock icon of \"Work\" failed: no Dock icon opens the app copy"))
    }

    @Test func aLinkAtThePlaceOfTheCopyNeverPutsTheDockIconOfItsTargetAtRisk() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        let regular = scene.root.appendingPathComponent("Regular Brave.app", isDirectory: true)
        try FileManager.default.moveItem(at: copy, to: regular)
        try FileManager.default.createSymbolicLink(at: copy, withDestinationURL: regular)
        scene.dock.tiles = [mail, tileTheDockMade(for: regular)]
        #expect(try profiles.list().map(\.dockOpensTheCopy) == [false])
        #expect(refusal { try profiles.fixDockIcon(work) } == "no Brave copy for \"Work\". Add the profile first.")
        #expect(scene.dock.timesSaved == 0 && scene.dock.tiles == [mail, tileTheDockMade(for: regular)])
    }

    @Test func fixingIsRefusedWhenTheLauncherIsMissing() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: launcher)
        scene.dock.tiles = [tileTheDockMade(for: copy)]
        #expect(refusal { try profiles.fixDockIcon(work) } == "the launcher of \"Work\" is missing. Add the profile again.")
        #expect(scene.dock.timesSaved == 0 && scene.dock.tiles == [tileTheDockMade(for: copy)])
    }

    @Test func aDockThatRefusesTheChangeIsReportedAfterTheAddressesWereLogged() throws {
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        scene.dock.tiles = [mail, tileTheDockMade(for: copy)]
        scene.dock.refuses = true
        #expect(refusal { try profiles.fixDockIcon(work) } == "the fake Dock refused.")
        let old = tileTheDockMade(for: copy).address ?? ""
        let new = DockTile(opening: launcher).address ?? ""
        #expect(scene.log.contains("Changing the Dock icon that opens \(old) into one that opens \(new)."))
        #expect(scene.log.contains("Fixing the Dock icon of \"Work\" failed: the fake Dock refused."))
    }
}
