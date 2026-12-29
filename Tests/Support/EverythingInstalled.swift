#if DEBUG
import Foundation
@testable import SplitterCore

extension ProfileScene {
    var oldShortcut: URL { locations.launchers.appendingPathComponent("Brave Lab (old shortcut).app", isDirectory: true) }
    var appWithAnotherIdentifier: URL { locations.launchers.appendingPathComponent("Brave Personal.app", isDirectory: true) }
    var unknownFile: URL { locations.base.appendingPathComponent("my-notes.txt") }
    var otherBrowser: URL { root.appendingPathComponent("browsers/Other Browser.app", isDirectory: true) }

    var regularBraveBookmarks: URL {
        locations.home.appendingPathComponent("Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks")
    }

    func makeEverythingAsTheBashScriptsDid() throws {
        try makeProfileAsTheBashInstallerDid("Work")
        try makeProfileAsTheBashInstallerDid("Client A")
        try makeMaster()
        try makeBrave(at: locations.retiredCopies.appendingPathComponent("Brave Work 20300101-120000.app"),
                      version: "157.1.99.1")
        try makeRouterAsTheBashInstallerDid()
        try makeDailyJobAsTheBashInstallerDid()
        for name in ["icon-tool", "update.log", "update.log.1"] {
            try write(name, to: locations.base.appendingPathComponent(name))
        }
        try makeStrangers()
    }

    func makeTheSwiftMadePieces() throws {
        try write("installed psplit", to: locations.installedPsplit)
        try write("installed launcher", to: locations.installedLauncher)
        let personal = try name("Personal 2")
        try LauncherApp(app: locations.launcher(of: personal))
            .create(for: personal, .brave, program: ProfileScene.launcherProgramBytes, icon: Data("icon".utf8),
                    signing: AdHocSigning(tools: FakeLaunchdAndRouter(), verifier: verifier))
        try makeBrave(at: locations.appCopy(of: personal), version: ProfileScene.masterVersion)
        try write("bookmarks of Personal 2\n", to: bookmarks(of: personal))
    }

    func makeStrangers() throws {
        try write("mine\n", to: unknownFile)
        try makeLauncher(at: oldShortcut, identifier: "local.brave-profile.Profile-1", name: nil)
        try makeLauncher(at: appWithAnotherIdentifier, identifier: "com.example.other", name: "Personal")
        try write("other\n", to: locations.launchers.appendingPathComponent("Other.app/marker"))
        try write("regular bookmarks\n", to: regularBraveBookmarks)
        try write("outside\n", to: outside.appendingPathComponent("keep-me"))
        try makeApp(at: otherBrowser, identifier: "com.example.browser")
    }

    var strangersAreKept: Bool {
        [oldShortcut.appendingPathComponent("Contents/Info.plist"),
         appWithAnotherIdentifier.appendingPathComponent("Contents/Resources/profile-name"),
         locations.launchers.appendingPathComponent("Other.app/marker"), unknownFile, regularBraveBookmarks,
         outside.appendingPathComponent("keep-me")].allSatisfy(Files.isFileNotLink)
    }

    var everythingOfOursIsGone: Bool {
        let ours = names(in: locations.launchers).filter { !["Brave Lab (old shortcut).app", "Brave Personal.app", "Other.app"].contains($0) }
        let kept = exists(locations.profileData) ? ["data", "my-notes.txt", "router"] : ["my-notes.txt"]
        let inBase = names(in: locations.base).filter { !kept.contains($0) }
        return ours.isEmpty && inBase.isEmpty && !exists(locations.updateAgent)
    }

    func bookmarksAreKept(of text: String) -> Bool {
        (try? name(text)).flatMap { self.text(of: bookmarks(of: $0)) } == "bookmarks of \(text)\n"
    }
}
#endif
