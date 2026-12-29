#if DEBUG
import Foundation
@testable import SplitterCore

final class UnreachableSites: SiteFetcher {
    private(set) var asked: [String] = []

    func answer(from address: SiteAddress, atMost limit: Int, stayingIn site: Site) throws -> SiteAnswer {
        asked.append(address.text)
        throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
    }
}

final class ProfileScene {
    static let launcherProgramBytes = Data("the launcher program".utf8)
    static let masterVersion = "159.1.101.5"
    static let chromeVersion = "158.0.8127.108"

    let root: URL
    let locations: Locations
    let apps = RecordingApps()
    let dock = RecordingDock()
    let system = FakeLaunchdAndRouter()
    let icons: RecordingIcons
    let unreachableSites = UnreachableSites()
    let now = Date(timeIntervalSince1970: 1_900_000_000)
    lazy var sites: SiteFetcher = unreachableSites
    var verifier = TeamFileVerifier()
    var userID = getuid()
    var shown: [String] = []
    var warned: [String] = []
    private let files = FileManager.default

    init() throws {
        let scratch = ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory()
        let made = URL(fileURLWithPath: scratch, isDirectory: true)
            .appendingPathComponent("splitter-profiles-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: made.appendingPathComponent("home/.Trash"), withIntermediateDirectories: true)
        guard let real = realpath(made.path, nil) else { throw Problem("the test folder has no real path.") }
        defer { free(real) }
        root = URL(fileURLWithPath: String(cString: real), isDirectory: true)
        locations = Locations(home: root.appendingPathComponent("home", isDirectory: true),
                              systemApplications: root.appendingPathComponent("Applications", isDirectory: true))
        icons = RecordingIcons(watching: root.appendingPathComponent("no-live-copy"))
        try write(ProfileScene.launcherProgramBytes, to: launcherProgram)
    }

    func remove() {
        try? files.removeItem(at: root)
    }

    var launcherProgram: URL { root.appendingPathComponent("bin/Launcher") }
    var outside: URL { root.appendingPathComponent("outside", isDirectory: true) }

    var trash: URL { locations.home.appendingPathComponent(".Trash", isDirectory: true) }
    var output: Output { Output(line: { self.shown.append($0) }, warning: { self.warned.append($0) }) }

    var mac: Mac {
        Mac(locations: locations, userID: userID, verifier: verifier, icons: icons, apps: apps, dock: dock, tools: system,
            trash: FolderTrash(folder: trash), webLinkOpeners: system, routerProcesses: system,
            fetcher: { _ in NoFetcher() }, sites: { [sites] _ in sites }, now: { self.now },
            wait: { [system] seconds, _ in system.pauses.append(seconds) }, freeBytes: { _ in 800_000_000_000 })
    }

    var profiles: Profiles { Profiles(mac: mac, output: output) }

    var installer: ProfileInstaller {
        ProfileInstaller(locations: locations, bundleCheck: BrowserBundleCheck(verifier: verifier),
                         signing: AdHocSigning(tools: system, verifier: verifier), output: output)
    }
    var log: String { text(of: locations.launcherLog) ?? "" }

    func name(_ text: String) throws -> ProfileName {
        guard let name = ProfileName(text) else { throw Problem("the test name is not valid.") }
        return name
    }

    func colour(_ text: String) throws -> IconColour {
        guard let colour = IconColour(text) else { throw Problem("the test colour is not valid.") }
        return colour
    }

    func write(_ bytes: Data, to file: URL) throws {
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: file)
    }

    func write(_ text: String, to file: URL) throws {
        try write(Data(text.utf8), to: file)
    }

    func text(of file: URL) -> String? {
        try? String(contentsOf: file, encoding: .utf8)
    }

    func exists(_ place: URL) -> Bool {
        Files.existsEvenAsLink(place)
    }

    func names(in folder: URL) -> [String] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func permissions(of place: URL) -> Int? {
        ((try? files.attributesOfItem(atPath: place.path))?[.posixPermissions] as? NSNumber)?.intValue
    }

    func setPermissions(_ permissions: Int, of place: URL) throws {
        try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: place.path)
    }

    func makeBrave(at app: URL, version: String, team: String = Brave.teamIdentifier) throws {
        let facts = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": version], format: .xml, options: 0)
        try write(facts, to: app.appendingPathComponent("Contents/Info.plist"))
        try write(team, to: app.appendingPathComponent("Contents/team"))
        try write(try TestPicture.braveIcon(), to: app.appendingPathComponent("Contents/Resources/app.icns"))
    }

    func makeChrome(at app: URL, version: String, team: String = Chrome.teamIdentifier) throws {
        let facts: [String: Any] = ["CFBundleShortVersionString": version, "KSVersion": version,
                                    "CFBundleIdentifier": Chrome.bundleIdentifier]
        try write(try PropertyListSerialization.data(fromPropertyList: facts, format: .xml, options: 0),
                  to: app.appendingPathComponent("Contents/Info.plist"))
        try write(team, to: app.appendingPathComponent("Contents/team"))
        try write(Chrome.bundleIdentifier, to: app.appendingPathComponent("Contents/identifier"))
        try write(try TestPicture.braveIcon(), to: app.appendingPathComponent("Contents/Resources/app.icns"))
    }

    func makeInstalledChrome(_ version: String = ProfileScene.chromeVersion) throws {
        try makeChrome(at: locations.installedChrome, version: version)
    }

    func makeGoogleUpdaterTool(team: String = Chrome.teamIdentifier) throws {
        try write("team=\(team)\n", to: locations.googleUpdaterTool)
    }

    var googleUpdaterCalls: [[String]] {
        system.calls.filter { $0.tool == locations.googleUpdaterTool }.map(\.arguments)
    }

    func makeMaster(_ version: String = ProfileScene.masterVersion, team: String = Brave.teamIdentifier) throws {
        try makeBrave(at: locations.masterApp, version: version, team: team)
    }

    func makeLauncher(at app: URL, identifier: String, name: String?) throws {
        let facts = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
        try write(facts, to: app.appendingPathComponent("Contents/Info.plist"))
        try write("launch\n", to: app.appendingPathComponent("Contents/MacOS/launch"))
        try files.createDirectory(at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true)
        if let name {
            try write(name, to: app.appendingPathComponent("Contents/Resources/profile-name"))
        }
    }

    func makeProfileAsTheBashInstallerDid(_ text: String, version: String = "158.1.100.59") throws {
        let profile = try name(text)
        let identifier = "local.brave-profile." + text.replacingOccurrences(of: " ", with: "-")
        try makeLauncher(at: locations.launcher(of: profile), identifier: identifier, name: text)
        try makeBrave(at: locations.appCopy(of: profile), version: version)
        try write("bookmarks of \(text)\n", to: bookmarks(of: profile))
        try write("icon\n", to: locations.icon(of: profile))
        try write("#3366CC\n", to: locations.colour(of: profile))
        try write("logo\n", to: locations.logo(of: profile))
        try write("1.2.3\n", to: locations.notice("restart-\(text)"))
    }

    func bookmarks(of profile: ProfileName) -> URL {
        locations.data(of: profile).appendingPathComponent("Default/Bookmarks")
    }

    func everyPathButTheLog() -> [String] {
        let all = files.enumerator(atPath: root.path)?.allObjects.compactMap { $0 as? String } ?? []
        return all.filter { !$0.hasSuffix("/launcher.log") }.sorted()
    }

    func namesInTrash(startingWith start: String) -> [String] {
        names(in: trash).filter { $0.hasPrefix(start) }
    }
}
#endif
