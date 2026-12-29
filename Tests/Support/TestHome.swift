#if DEBUG
import Foundation
@testable import SplitterCore

struct TestHome {
    let root: URL
    let locations: Locations
    let now = Date()

    init() throws {
        let scratch = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.temporaryDirectory
        root = scratch.appendingPathComponent("splitter-tests-\(UUID().uuidString)", isDirectory: true)
        locations = Locations(home: root.appendingPathComponent("home", isDirectory: true),
                              systemApplications: root.appendingPathComponent("Applications", isDirectory: true))
        try FileManager.default.createDirectory(at: locations.appCopies, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: locations.profileData, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    func makeApp(at app: URL, version: String, team: String = Brave.teamIdentifier) throws {
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": version], format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        try Data(team.utf8).write(to: contents.appendingPathComponent("team"))
    }

    func installProfile(_ profile: ProfileName, version: String) throws {
        try makeApp(at: locations.appCopy(of: profile), version: version)
        try FileManager.default.createDirectory(at: locations.data(of: profile), withIntermediateDirectories: true)
    }

    func copyVersion(of profile: ProfileName) -> String? {
        Version.ofApp(at: locations.appCopy(of: profile))?.description
    }

    func incomingCopy(of profile: ProfileName) -> URL {
        locations.incomingCopy(of: profile, madeByProcess: ProcessInfo.processInfo.processIdentifier)
    }

    func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func installUpdater(lastChanged: Date? = nil) throws {
        try installUpdater(at: locations.installedPsplit, lastChanged: lastChanged)
    }

    var mac: Mac {
        Mac(locations: locations, userID: getuid(), verifier: TeamFileVerifier(),
            icons: RecordingIcons(watching: root.appendingPathComponent("no-live-copy")), apps: RecordingApps(),
            dock: RecordingDock(), tools: RecordingTools(), trash: FolderTrash(folder: root.appendingPathComponent("trash", isDirectory: true)),
            webLinkOpeners: FakeLaunchdAndRouter(), routerProcesses: FakeLaunchdAndRouter(),
            fetcher: { _ in NoFetcher() }, sites: { _ in UnreachableSites() }, now: { [now] in now },
            wait: { _, _ in }, freeBytes: { _ in 800_000_000_000 })
    }

    func installUpdater(at program: URL, lastChanged: Date? = nil) throws {
        try write("placeholder\n", to: program)
        var facts: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        facts[.modificationDate] = lastChanged
        try FileManager.default.setAttributes(facts, ofItemAtPath: program.path)
    }

    func writeStatus(result: String, checkAge: Int, successAge: Int, error: String) throws {
        let seconds = Int(now.timeIntervalSince1970)
        let lines = [
            "last_check=some time",
            "last_check_epoch=\(seconds - checkAge)",
            "last_result=\(result)",
            "last_success=2026-11-20 10:00:00",
            "last_success_epoch=\(seconds - successAge)",
            "last_error=\(error)",
        ]
        try write(lines.joined(separator: "\n") + "\n", to: locations.updateStatus)
        try installUpdater()
    }

    var launcherLog: String {
        (try? String(contentsOf: locations.launcherLog, encoding: .utf8)) ?? ""
    }

    func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func exists(_ place: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: place.path)) != nil
    }
}

struct TeamFileVerifier: SignatureVerifier {
    var rejectsFreshCopies = false
    var rejectsAdHocApps = false
    var rejectsAdHocAppsIn: URL?

    func verify(_ code: URL, meeting requirement: SigningRequirement) throws {
        if requirement == RouterApp.adHocSignature || requirement.text.hasPrefix("identifier \"\(LauncherIdentifier.start)") {
            return try verifyAdHoc(code)
        }
        if Files.isFile(code) {
            return try verifyImage(code, meeting: requirement)
        }
        let isFreshCopy = code.lastPathComponent.hasPrefix(".incoming-")
        let lacksNotarization = requirement == Brave.notarizedApp && isMarked(code, "not-notarized")
        guard let team = TeamFileVerifier.team(meeting: requirement), fact("team", of: code) == team,
              !isMarked(code, "bad-signature"), !lacksNotarization, !(rejectsFreshCopies && isFreshCopy) else {
            throw Problem("the fake signature is not from Brave.")
        }
    }

    private static func team(meeting requirement: SigningRequirement) -> String? {
        if [Brave.developerIDApp, Brave.notarizedApp].contains(requirement) { return Brave.teamIdentifier }
        return requirement == Chrome.developerIDApp ? Chrome.teamIdentifier : nil
    }

    private func verifyAdHoc(_ app: URL) throws {
        let isSigned = (try? Data(contentsOf: FakeSignature.file(in: app))) == FakeSignature.seal(of: app)
        let isInRefusedPlace = app.deletingLastPathComponent().path == rejectsAdHocAppsIn?.path
        guard isSigned, !rejectsAdHocApps, !isInRefusedPlace else {
            throw Problem("the fake ad hoc signature is missing.")
        }
    }

    private func verifyImage(_ image: URL, meeting requirement: SigningRequirement) throws {
        if requirement == Chrome.updaterTool {
            guard FakeImage.fact("team", of: image) == Chrome.teamIdentifier else {
                throw Problem("the fake tool signature is not from Google.")
            }
            return
        }
        guard requirement == Brave.notarizedDiskImage, FakeImage.fact("team", of: image) == Brave.teamIdentifier,
              FakeImage.fact("notarized", of: image) != "no" else {
            throw Problem("the fake image signature is not from Brave.")
        }
    }

    func signer(of code: URL) -> CodeSigner? {
        if Files.isFile(code) {
            return CodeSigner(team: FakeImage.fact("signer", of: code) ?? FakeImage.fact("team", of: code), identifier: "image")
        }
        return CodeSigner(team: fact("team", of: code), identifier: fact("identifier", of: code))
    }

    private func fact(_ name: String, of app: URL) -> String? {
        try? String(contentsOf: app.appendingPathComponent("Contents/\(name)"), encoding: .utf8)
    }

    private func isMarked(_ app: URL, _ marker: String) -> Bool {
        Files.isFile(app.appendingPathComponent("Contents/\(marker)"))
    }
}

enum FakeSignature {
    static func file(in app: URL) -> URL {
        app.appendingPathComponent("Contents/signed-ad-hoc")
    }

    static func seal(of app: URL) -> Data {
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let paths = (FileManager.default.enumerator(atPath: contents.path)?.allObjects as? [String] ?? []).sorted()
        let lines = paths.filter { $0 != file(in: app).lastPathComponent }.map { path in
            path + " " + ((try? FileDigest.sha256(of: contents.appendingPathComponent(path))) ?? "folder")
        }
        return Data(lines.joined(separator: "\n").utf8)
    }
}

enum FakeImage {
    static func content(holding fixture: String, team: String = Brave.teamIdentifier, extraFacts: [String] = []) -> Data {
        Data((["image=\(fixture)", "team=\(team)"] + extraFacts).joined(separator: "\n").appending("\n").utf8)
    }

    static func fact(_ name: String, of image: URL) -> String? {
        let lines = ((try? String(contentsOf: image, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
        return lines.first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) }
    }
}

final class RecordingIcons: IconApplier {
    struct Call {
        let picture: URL
        let target: URL
        let liveCopyVersion: String?
        let targetTopFolder: [String]
    }

    private let liveCopy: URL
    var refuses = false
    var destroysTheFreshCopy = false
    var whenApplied: () -> Void = {}
    private(set) var calls: [Call] = []

    init(watching liveCopy: URL) {
        self.liveCopy = liveCopy
    }

    func apply(_ picture: URL, to app: URL) throws {
        let topFolder = (try? FileManager.default.contentsOfDirectory(atPath: app.path)) ?? []
        calls.append(Call(picture: picture, target: app, liveCopyVersion: Version.ofApp(at: liveCopy)?.description,
                          targetTopFolder: topFolder))
        if destroysTheFreshCopy { try FileManager.default.removeItem(at: app) }
        if refuses { throw Problem("the fake icon was refused.") }
        try giveIcon(to: app)
        whenApplied()
    }

    func hasIcon(_ app: URL) -> Bool {
        Files.isFile(iconFile(in: app))
    }

    func remove(from app: URL) throws {
        guard hasIcon(app) else { return }
        try FileManager.default.removeItem(at: iconFile(in: app))
    }

    func giveIcon(to app: URL) throws {
        try Data().write(to: iconFile(in: app))
    }

    private func iconFile(in app: URL) -> URL {
        app.appendingPathComponent("Icon\r")
    }
}

final class RecordingApps: Apps {
    struct Start {
        let app: URL
        let arguments: [String]
    }

    var running: [URL] = []
    var inUseByOtherProcesses: [URL] = []
    var aliveProcesses: [pid_t] = []
    var refusesToStart = false
    var refusesToOpen = false
    var refusesToQuit = false
    private(set) var starts: [Start] = []
    private(set) var broughtToFront: [URL] = []
    private(set) var askedToQuit: [URL] = []
    private(set) var askedToQuitOtherData: [URL] = []

    func isRunning(_ app: URL) -> Bool {
        running.contains(app)
    }

    func hasOtherProcesses(startedFrom app: URL) -> Bool {
        inUseByOtherProcesses.contains(app)
    }

    func isSeenToRunWithOtherData(_ app: URL) -> Bool {
        inUseByOtherProcesses.contains(app)
    }

    func bringToFront(_ app: URL) throws {
        if refusesToOpen { throw CocoaError(.fileNoSuchFile) }
        broughtToFront.append(app)
    }

    func startNewInstance(of app: URL, arguments: [String]) throws {
        if refusesToStart { throw CocoaError(.fileNoSuchFile) }
        starts.append(Start(app: app, arguments: arguments))
    }

    func quitEveryProcess(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        askedToQuit.append(app)
        if !refusesToQuit {
            running.removeAll { $0 == app }
            inUseByOtherProcesses.removeAll { $0 == app }
        }
        return !isInUse(app)
    }

    func quitProcessesWithOtherData(startedFrom app: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        askedToQuitOtherData.append(app)
        if !refusesToQuit { inUseByOtherProcesses.removeAll { $0 == app } }
        return !inUseByOtherProcesses.contains(app)
    }

    func isAlive(_ process: pid_t) -> Bool {
        aliveProcesses.contains(process)
    }
}

struct FixedProcessArguments: ProcessArguments {
    var byProcess: [pid_t: [String]] = [:]

    func arguments(of process: pid_t) -> [String]? {
        byProcess[process]
    }
}

final class RecordingDock: Dock {
    var tiles: [DockTile] = []
    var refuses = false
    private(set) var timesSaved = 0

    func appTiles() -> [DockTile] {
        tiles
    }

    func replaceAppTiles(with tiles: [DockTile]) throws {
        if refuses { throw Problem("the fake Dock refused.") }
        self.tiles = tiles
        timesSaved += 1
    }
}

final class RecordingTools: ToolRunner {
    struct Call: Equatable {
        let tool: URL
        let arguments: [String]
    }

    var result = ToolResult(exitStatus: 0, output: "")
    private(set) var calls: [Call] = []

    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
        calls.append(Call(tool: tool, arguments: arguments))
        return result
    }
}
#endif
