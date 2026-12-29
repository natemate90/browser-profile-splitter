import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct LauncherIdentifierTests {
    @Test(arguments: [("Work", "local.brave-profile.Work"), ("Client A", "local.brave-profile.Client-A"),
                      ("Client-A", "local.brave-profile.Client-A"), ("A  B ", "local.brave-profile.A--B-")])
    func isTheNameWithEachSpaceWrittenAsADashAsTheBashInstallerDid(_ name: String, _ identifier: String) throws {
        #expect(LauncherIdentifier.of(try #require(ProfileName(name))) == identifier)
    }
}

@Suite struct ProfileInstallerTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
    }

    private var locations: Locations { scene.locations }
    private var launcher: LauncherApp { LauncherApp(app: locations.launcher(of: work)) }

    private func stopMessage(installing profile: ProfileName) -> String? {
        do {
            try scene.installer.install(profile, browser: .brave, launcher: scene.launcherProgram)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private var nothingIsLeftBehind: Bool {
        scene.names(in: locations.launchers).isEmpty && scene.names(in: locations.appCopies).isEmpty
            && scene.names(in: locations.profileData).isEmpty
    }

    private func facts(of app: URL) throws -> [String: Any] {
        let bytes = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return try #require(try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
    }

    @Test func makesTheAppCopyTheEmptyDataFolderAndTheLauncher() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        #expect(stopMessage(installing: work) == nil)
        #expect(Version.ofApp(at: locations.appCopy(of: work))?.description == ProfileScene.masterVersion)
        #expect(scene.names(in: locations.appCopies) == ["Brave Work.app"])
        #expect(scene.names(in: locations.data(of: work)).isEmpty)
        #expect(scene.permissions(of: locations.data(of: work)) == 0o700)
        #expect(launcher.profile == work)
        #expect(scene.shown.contains("Using Brave \(ProfileScene.masterVersion) from \(locations.masterApp.path)."))
    }

    @Test func theLauncherIsBuiltAroundTheLauncherProgram() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try scene.installer.install(work, browser: .brave, launcher: scene.launcherProgram)
        #expect(try Data(contentsOf: launcher.program) == ProfileScene.launcherProgramBytes)
        #expect(launcher.program.lastPathComponent == "launch")
        #expect(scene.permissions(of: launcher.program) == 0o755)
        #expect(scene.text(of: launcher.nameFile) == "Work")
        #expect(try Data(contentsOf: launcher.icon) == TestPicture.braveIcon())
        #expect(try ProfileName.ofLauncher(executable: launcher.program) == work)
        for folder in [launcher.app, launcher.contents, launcher.programFolder, launcher.resources] {
            #expect(scene.permissions(of: folder) == 0o755)
        }
        for file in [launcher.facts, launcher.nameFile, launcher.icon] {
            #expect(scene.permissions(of: file) == 0o644)
        }
    }

    @Test func theWholeLauncherIsSignedAlsoAfterItsIconAndProgramChange() throws {
        defer { scene.remove() }
        let program = try Data(contentsOf: URL(fileURLWithPath: "/usr/bin/true"))
        let verifier = CodeSignatureVerifier()
        let signing = AdHocSigning(tools: ProcessToolRunner(), verifier: verifier)
        try FileManager.default.createDirectory(at: locations.launchers, withIntermediateDirectories: true)
        try launcher.create(for: work, .brave, program: program, icon: Data("icon".utf8), signing: signing)
        #expect(launcher.isSigned(accordingTo: verifier))
        try launcher.replaceIcon(with: Data("another icon".utf8))
        #expect(!launcher.isSigned(accordingTo: verifier))
        try launcher.replaceProgram(with: program, signing: signing)
        #expect(launcher.isSigned(accordingTo: verifier))
        try Files.replace(launcher.program, with: program, permissions: 0o755)
        #expect(!launcher.isSigned(accordingTo: verifier))
    }

    @Test func aLauncherThatCannotBeSignedLeavesNothingBehind() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        scene.system.refusesToSign = true
        #expect(stopMessage(installing: work)
            == "the launcher could not be signed. codesign said: the fake tool refused. Nothing was set up.")
        #expect(nothingIsLeftBehind)
    }

    @Test func theInfoFileHoldsEveryKeyTheBashInstallerWroteWithTheSameIdentifier() throws {
        defer { scene.remove() }
        let clientA = try scene.name("Client A")
        try scene.makeMaster()
        try scene.installer.install(clientA, browser: .brave, launcher: scene.launcherProgram)
        let facts = try facts(of: locations.launcher(of: clientA))
        #expect(facts.keys.sorted() == ["CFBundleExecutable", "CFBundleIconFile", "CFBundleIdentifier", "CFBundleName",
                                        "CFBundlePackageType", "CFBundleVersion", "LSUIElement"])
        #expect(facts["CFBundleName"] as? String == "Brave Client A")
        #expect(facts["CFBundleIdentifier"] as? String == "local.brave-profile.Client-A")
        #expect(facts["CFBundleExecutable"] as? String == "launch")
        #expect(facts["CFBundleIconFile"] as? String == "app")
        #expect(facts["CFBundlePackageType"] as? String == "APPL")
        #expect(facts["CFBundleVersion"] as? String == "1")
        #expect(facts["LSUIElement"] as? Bool == true)
        let text = try #require(scene.text(of: InfoPlist.file(ofApp: locations.launcher(of: clientA))))
        #expect(text.hasPrefix("<?xml"))
    }

    @Test func copiesFromTheInstalledBraveWhenItIsNewerThanTheMaster() throws {
        defer { scene.remove() }
        try scene.makeMaster("159.1.101.5")
        try scene.makeBrave(at: locations.installedBrave, version: "159.1.101.9")
        try scene.installer.install(work, browser: .brave, launcher: scene.launcherProgram)
        #expect(Version.ofApp(at: locations.appCopy(of: work))?.description == "159.1.101.9")
    }

    @Test func skipsASourceThatFailsItsSignatureCheck() throws {
        defer { scene.remove() }
        try scene.makeMaster("159.1.101.9", team: "EVILTEAM99")
        try scene.makeBrave(at: locations.installedBrave, version: "159.1.101.5")
        try scene.installer.install(work, browser: .brave, launcher: scene.launcherProgram)
        #expect(Version.ofApp(at: locations.appCopy(of: work))?.description == "159.1.101.5")
    }

    @Test func refusesWhenNoBravePassesItsSignatureCheck() throws {
        defer { scene.remove() }
        try scene.makeMaster(team: "EVILTEAM99")
        #expect(stopMessage(installing: work) == "no Brave app passed its signature check. Looked at "
            + "\(locations.masterApp.path) and \(locations.installedBrave.path). Fetch Brave with the updater first.")
        #expect(nothingIsLeftBehind)
    }

    @Test func refusesWhenTheLauncherProgramIsMissing() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try FileManager.default.removeItem(at: scene.launcherProgram)
        #expect(stopMessage(installing: work) == "the Launcher program was not found at \(scene.launcherProgram.path).")
        #expect(nothingIsLeftBehind)
    }

    @Test func refusesWhenBraveHasNoIcon() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        let icon = locations.masterApp.appendingPathComponent("Contents/Resources/app.icns")
        try FileManager.default.removeItem(at: icon)
        #expect(stopMessage(installing: work) == "Brave's icon was not found at \(icon.path).")
        #expect(nothingIsLeftBehind)
    }

    @Test(arguments: ["launcher", "app copy", "data folder", "link at the data folder"])
    func neverOverwritesAnyPartOfAnExistingProfile(_ part: String) throws {
        defer { scene.remove() }
        try scene.makeMaster()
        let places = ["launcher": locations.launcher(of: work), "app copy": locations.appCopy(of: work),
                      "data folder": locations.data(of: work), "link at the data folder": locations.data(of: work)]
        let place = try #require(places[part])
        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        if part.hasPrefix("link") {
            try FileManager.default.createSymbolicLink(at: place, withDestinationURL: scene.outside)
        } else {
            try scene.write("mine", to: place.appendingPathComponent("keep-me"))
        }
        let before = scene.everyPathButTheLog()
        let appExists = "a profile named \"Work\" already exists: \(place.path). "
            + "Choose another name, or remove that profile first."
        let dataExists = "a data folder for \"Work\" already exists: \(place.path). "
            + "A new profile only uses existing data when that is asked for. Choose another name, or ask for it."
        #expect(stopMessage(installing: work) == (part.contains("data") ? dataExists : appExists))
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test(arguments: [("Client A", "Client-A"), ("Client-A", "Client A")])
    func refusesANameThatWouldShareItsAppIdentifierWithAnExistingLauncher(_ existing: String, _ wanted: String) throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try scene.makeProfileAsTheBashInstallerDid(existing)
        let before = scene.everyPathButTheLog()
        #expect(stopMessage(installing: try scene.name(wanted)) == "the name \"\(wanted)\" cannot be used beside the "
            + "launcher \(locations.launchers.path)/Brave \(existing).app. Both would get the app id "
            + "local.brave-profile.Client-A, because a space and a dash are written the same way in it. "
            + "Choose another name.")
        #expect(scene.everyPathButTheLog() == before)
    }

    @Test func leavesNothingBehindWhenTheCopyOfBraveFailsItsCheck() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        scene.verifier = TeamFileVerifier(rejectsFreshCopies: true)
        #expect(stopMessage(installing: work) == "the copy of Brave failed its signature check. Nothing was set up.")
        #expect(nothingIsLeftBehind)
        #expect(scene.warned.isEmpty)
    }

    @Test func leavesNothingBehindWhenTheCopyCannotBeMade() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try scene.write("in the way", to: locations.appCopies)
        #expect(stopMessage(installing: work)?.hasSuffix("Nothing was set up.") == true)
        #expect(scene.names(in: locations.launchers).isEmpty && !scene.exists(locations.data(of: work)))
    }

    @Test func takesBackTheCopyAndTheDataFolderWhenTheLauncherCannotBeMade() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        try FileManager.default.createDirectory(at: locations.launchers, withIntermediateDirectories: true)
        try scene.setPermissions(0o500, of: locations.launchers)
        defer { try? scene.setPermissions(0o700, of: locations.launchers) }
        #expect(stopMessage(installing: work)?.hasSuffix("Nothing was set up.") == true)
        #expect(nothingIsLeftBehind)
    }

    @Test func aDataFolderThatGainedContentIsKeptAndSaidSoWhenTheRestIsTakenBack() throws {
        defer { scene.remove() }
        let data = locations.data(of: work)
        let fresh = locations.incomingCopy(of: work, madeByProcess: 1)
        try scene.write("typed in the meantime\n", to: data.appendingPathComponent("Default/Bookmarks"))
        try scene.makeBrave(at: fresh, version: "159.1.101.5")
        scene.installer.takeBack([.app(fresh), .emptyDataFolder(data)])
        #expect(scene.text(of: data.appendingPathComponent("Default/Bookmarks")) == "typed in the meantime\n")
        #expect(scene.warned == ["Could not remove \(data.path). You can delete it by hand."])
        #expect(!scene.exists(fresh))
    }

    @Test func aSecondTryWorksAfterAFailedOne() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        scene.verifier = TeamFileVerifier(rejectsFreshCopies: true)
        #expect(stopMessage(installing: work) != nil)
        scene.verifier = TeamFileVerifier()
        #expect(stopMessage(installing: work) == nil)
        #expect(launcher.profile == work)
    }

    @Test func removesALeftoverCopyOfAnInterruptedRunOfThisProcess() throws {
        defer { scene.remove() }
        try scene.makeMaster()
        let leftover = locations.incomingCopy(of: work, madeByProcess: ProcessInfo.processInfo.processIdentifier)
        try scene.write("half a copy", to: leftover.appendingPathComponent("Contents/half"))
        #expect(stopMessage(installing: work) == nil)
        #expect(scene.names(in: locations.appCopies) == ["Brave Work.app"])
        #expect(!scene.exists(locations.appCopy(of: work).appendingPathComponent("Contents/half")))
    }
}

@Suite struct LauncherAppTests {
    let scene: ProfileScene

    init() throws {
        scene = try ProfileScene()
    }

    private var app: URL { scene.locations.launchers.appendingPathComponent("Brave Work.app", isDirectory: true) }

    @Test func recognisesALauncherTheBashInstallerMade() throws {
        defer { scene.remove() }
        try scene.makeLauncher(at: app, identifier: "local.brave-profile.Work", name: "Work")
        #expect(LauncherApp(app: app).profile?.text == "Work")
    }

    @Test func doesNotRecogniseALauncherWithAnotherAppIdentifier() throws {
        defer { scene.remove() }
        try scene.makeLauncher(at: app, identifier: "com.example.other", name: "Work")
        #expect(LauncherApp(app: app).profile == nil)
    }

    @Test func doesNotRecogniseAnAppWithoutAProfileName() throws {
        defer { scene.remove() }
        try scene.makeLauncher(at: app, identifier: "local.brave-profile.Work", name: nil)
        #expect(LauncherApp(app: app).profile == nil)
    }

    @Test func doesNotRecogniseALauncherBehindALink() throws {
        defer { scene.remove() }
        let real = scene.outside.appendingPathComponent("Brave Work.app", isDirectory: true)
        try scene.makeLauncher(at: real, identifier: "local.brave-profile.Work", name: "Work")
        try FileManager.default.createDirectory(at: scene.locations.launchers, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: app, withDestinationURL: real)
        #expect(LauncherApp(app: app).profile == nil)
    }

    @Test func doesNotRecogniseAProfileNameThatIsALink() throws {
        defer { scene.remove() }
        try scene.makeLauncher(at: app, identifier: "local.brave-profile.Work", name: nil)
        try scene.write("Work", to: scene.outside.appendingPathComponent("name"))
        try FileManager.default.createSymbolicLink(at: LauncherApp(app: app).nameFile,
                                                   withDestinationURL: scene.outside.appendingPathComponent("name"))
        #expect(LauncherApp(app: app).profile == nil)
    }
}

@Suite struct LogFileFolderTests {
    @Test func makesItsFolderWhenThatIsMissing() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        #expect(!scene.exists(scene.locations.base))
        LogFile(scene.locations.launcherLog).record("First line.")
        #expect(scene.log.hasSuffix(" First line.\n"))
    }
}
