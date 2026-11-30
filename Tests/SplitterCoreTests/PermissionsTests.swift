import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct PermissionsTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeMaster()
        try scene.makeBuiltPrograms()
    }

    private var locations: Locations { scene.locations }

    private func doEverythingThatCreatesFiles() throws {
        _ = try scene.profiles.add(NewProfile(name: work, colour: try scene.colour("#3366CC")),
                                   launcher: scene.launcherProgram)
        try scene.profiles.changeIcon(IconRequest(name: work, label: IconLabel("Lab")), launcher: scene.launcherProgram)
        _ = try Updates(mac: scene.mac).turnOn(installing: scene.shipped)
        let status = UpdateStatus(text: "").recording(.ok, "Nothing to do.", at: scene.now, latestVersion: "1.101.5",
                                                      masterVersion: "159.1.101.5")
        #expect(status.replace(locations.updateStatus))
        let router = RouterSetup(mac: scene.mac)
        _ = try router.turnOn(installing: scene.builtLinkRouter)
        try router.settings.setSwitcherSeconds(1.5)
        try router.settings.setProfileOrder([work])
        try router.settings.setRules([SiteRule(site: SitePattern("example.com"), profiles: [work])], replacing: [])
        let places = RouterPlaces(locations: locations)
        ClickLog(places: places).record(Click(link: "https://example.com", copy: "Brave Work", found: "record", way: "1",
                                             outcome: "sent-front-yes", picked: "none",
                                             rule: .none))
        try Files.write("stamp\n", to: locations.notice("started"))
        LogFile(locations.updateLog).record("a line")
    }

    private func ownPaths() -> [String] {
        let skipped = [locations.appCopies.path + "/", locations.master.path]
        let all = (FileManager.default.subpaths(atPath: locations.base.path) ?? []).map { locations.base.path + "/" + $0 }
        return all.filter { path in !skipped.contains { path.hasPrefix($0) } }.sorted()
    }

    @Test func whatTheCoreCreatesHasItsOwnPermissionsWhateverTheUmaskIs() throws {
        defer { scene.remove() }
        let usual = umask(0)
        defer { umask(usual) }
        try doEverythingThatCreatesFiles()
        let programs = [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter].map(\.path)
        let unsafe = ownPaths().filter { path in
            let place = URL(fileURLWithPath: path)
            let wanted = Files.isFolder(place) || programs.contains(path) ? 0o700 : 0o600
            return scene.permissions(of: place) != wanted
        }
        #expect(unsafe == [])
        #expect(ownPaths().count > 15)
        for folder in [locations.launchers, locations.launchAgents] {
            #expect(scene.permissions(of: folder) == 0o700)
        }
        #expect(scene.permissions(of: locations.updateAgent) == 0o644)
        #expect(scene.permissions(of: locations.launcher(of: work)) == 0o755)
        #expect(scene.permissions(of: locations.routerApp) == 0o755)
    }

    @Test func aFileWhereAFolderBelongsIsNotTakenForTheFolder() throws {
        defer { scene.remove() }
        try scene.write("in the way", to: locations.icons)
        #expect(throws: POSIXError.self) { try Files.makeFolder(locations.icons) }
    }

    @Test func twoWritersOfOneFileNeverShareADraft() throws {
        defer { scene.remove() }
        let file = locations.router.appendingPathComponent("order")
        let settings = RouterSettings(folder: locations.router)
        let names = try ["Work", "Personal", "Client A"].map(scene.name)
        try Files.makeFolder(locations.router)
        DispatchQueue.concurrentPerform(iterations: 200) { round in
            try? settings.setProfileOrder(round.isMultiple(of: 2) ? names : names.reversed())
        }
        #expect(["Work\nPersonal\nClient A\n", "Client A\nPersonal\nWork\n"].contains(scene.text(of: file)))
        #expect(scene.names(in: locations.router) == ["order"])
    }
}

@Suite struct LogoSearchStopTests {
    @Test func aLogoSearchCanBeStoppedByItsCaller() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        let stop = StopRequest()
        var mac = scene.mac
        mac.sites = { HTTPSSiteFetcher(stop: $0) }
        stop.request()
        #expect(throws: StopRequested()) { _ = try Profiles(mac: mac).findLogo("https://example.com", stop: stop) }
    }

    @Test func profilesAreListedWithoutAnyLauncherProgram() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: scene.launcherProgram)
        let listed = try #require(try Profiles(mac: scene.mac).list().first)
        #expect(listed.name.text == "Work" && listed.isComplete && listed.colour?.text == "#3366CC")
        #expect(listed.label == nil && listed.icon == scene.locations.icon(of: listed.name) && listed.hasLogo)
    }
}
