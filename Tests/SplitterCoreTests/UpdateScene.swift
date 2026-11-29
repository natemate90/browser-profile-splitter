import Foundation
@testable import SplitterCore
@testable import SplitterTestSupport

extension UpdateOutcome {
    var code: Int32 {
        switch self {
        case .updated, .nothingToDo, .updateAvailable, .anotherRunIsInProgress: return 0
        case .failed(.refusedToStart): return 2
        case .failed(.stopped): return 143
        case .failed: return 1
        }
    }
}

final class FakeBrave: Fetcher {
    var version = ""
    var feed = ""
    var image = Data()
    var failuresBeforeAnswering = 0
    var failure = FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
    var imageFailure: FetchFailure?
    var unexpectedError: Error?
    var progressSteps = 4
    var beforeAnswering: (URL) -> Void = { _ in }
    private(set) var requests: [URL] = []

    var imageRequests: Int { requests.filter { $0.pathExtension == "dmg" }.count }

    func smallAnswer(from address: URL, atMost limit: Int) throws -> Data {
        try record(address)
        let answer = try smallAnswer(at: address)
        guard answer.count <= limit else { throw FetchFailure.largerThanAllowed }
        return answer
    }

    func download(_ address: URL, to file: URL, atMost limit: Int, progress: @escaping (Int) -> Void) throws {
        try record(address)
        if let imageFailure { throw imageFailure }
        guard address.host == "updates-cdn.bravesoftware.com" else {
            throw FetchFailure.noAnswer(reason: FetchReason.serverError)
        }
        guard image.count <= limit else { throw FetchFailure.largerThanAllowed }
        try image.write(to: file)
        (1...progressSteps).forEach { progress(image.count * $0 / progressSteps) }
    }

    private func record(_ address: URL) throws {
        requests.append(address)
        beforeAnswering(address)
        if let unexpectedError { throw unexpectedError }
        guard failuresBeforeAnswering == 0 else {
            failuresBeforeAnswering -= 1
            throw failure
        }
    }

    private func smallAnswer(at address: URL) throws -> Data {
        switch address.absoluteString {
        case "https://versions.brave.com/latest/release-macos-arm64.version":
            return Data(version.utf8)
        case "https://updates.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/appcast.xml":
            return Data(feed.utf8)
        default:
            throw FetchFailure.noAnswer(reason: FetchReason.serverError)
        }
    }
}

final class FakeMacTools: ToolRunner {
    private let images: URL
    var refusesToAttach = false
    var refusesToDetach = false
    var afterRunning: (RecordingTools.Call) -> Void = { _ in }
    private(set) var calls: [RecordingTools.Call] = []
    private(set) var imagesStillAttached = 0

    init(images: URL) {
        self.images = images
    }

    var imageActions: [String] {
        calls.filter { $0.tool.path == "/usr/bin/hdiutil" }.compactMap(\.arguments.first)
    }

    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
        let call = RecordingTools.Call(tool: tool, arguments: arguments)
        calls.append(call)
        defer { afterRunning(call) }
        switch (tool.path, arguments.first) {
        case ("/usr/bin/hdiutil", "attach"):
            return result(of: attach(arguments))
        case ("/usr/bin/hdiutil", "detach"):
            return result(of: detach(arguments))
        case ("/usr/sbin/spctl", _):
            return assess(arguments.last ?? "")
        default:
            return ToolResult(exitStatus: 1, output: "")
        }
    }

    private func result(of succeeded: Bool) -> ToolResult {
        ToolResult(exitStatus: succeeded ? 0 : 1, output: "")
    }

    private func attach(_ arguments: [String]) -> Bool {
        guard !refusesToAttach, arguments.count == 8,
              let fixture = FakeImage.fact("image", of: URL(fileURLWithPath: arguments[7])) else { return false }
        let content = images.appendingPathComponent(fixture, isDirectory: true)
        let mountPoint = URL(fileURLWithPath: arguments[6], isDirectory: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: content.path) else { return false }
        imagesStillAttached += 1
        return names.allSatisfy { name in
            (try? FileManager.default.copyItem(at: content.appendingPathComponent(name),
                                               to: mountPoint.appendingPathComponent(name))) != nil
        }
    }

    private func detach(_ arguments: [String]) -> Bool {
        guard !refusesToDetach, arguments.count >= 2 else { return false }
        let mountPoint = URL(fileURLWithPath: arguments[1], isDirectory: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: mountPoint.path) else { return false }
        names.forEach { try? FileManager.default.removeItem(at: mountPoint.appendingPathComponent($0)) }
        imagesStillAttached -= 1
        return true
    }

    private func assess(_ app: String) -> ToolResult {
        let contents = URL(fileURLWithPath: app, isDirectory: true).appendingPathComponent("Contents", isDirectory: true)
        guard let team = try? String(contentsOf: contents.appendingPathComponent("team"), encoding: .utf8) else {
            return ToolResult(exitStatus: 3, output: "\(app): rejected\n")
        }
        if Files.isFile(contents.appendingPathComponent("not-notarized")) {
            return ToolResult(exitStatus: 3, output: "\(app): rejected\nsource=Unnotarized Developer ID\n")
        }
        let origin = "origin=Developer ID Application: Test Maker (v1) (\(team))"
        return ToolResult(exitStatus: 0, output: "\(app): accepted\nsource=Notarized Developer ID\n\(origin)\n")
    }
}

final class WatchedVerifier: SignatureVerifier {
    struct Check: Equatable {
        let code: String
        let requirement: SigningRequirement
    }

    var fake = TeamFileVerifier()
    var afterVerifying: (URL) -> Void = { _ in }
    private(set) var checks: [Check] = []

    func verify(_ code: URL, meeting requirement: SigningRequirement) throws {
        checks.append(Check(code: code.lastPathComponent, requirement: requirement))
        try fake.verify(code, meeting: requirement)
        afterVerifying(code)
    }

    func signer(of code: URL) -> CodeSigner? {
        fake.signer(of: code)
    }
}

final class UpdateScene {
    static let announcedVersion = "1.101.5"
    static let announcedBuild = "201.5"
    static let announcedApp = "159.1.101.5"
    static let oldApp = "158.1.100.59"
    static let downloadAddress
        = "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg"

    let home: TestHome
    let brave = FakeBrave()
    let tools: FakeMacTools
    let apps = RecordingApps()
    let verifier = WatchedVerifier()
    let stop = StopRequest()
    var userID = getuid()
    var freeBytes: Int? = 800_000_000_000
    var now = Date()
    private(set) var printed: [String] = []
    private(set) var warnings: [String] = []
    private(set) var pauses: [Int] = []
    private(set) var progress: [[Int]] = []

    init() throws {
        home = try TestHome()
        tools = FakeMacTools(images: home.root.appendingPathComponent("images", isDirectory: true))
    }

    var locations: Locations { home.locations }
    var master: URL { locations.masterApp }
    var output: String { printed.joined(separator: "\n") }
    var status: String { text(of: locations.updateStatus) }
    var log: String { text(of: locations.updateLog) }
    var masterVersion: String? { BraveVersion.ofApp(at: master)?.description }
    var masterMarker: String { text(of: master.appendingPathComponent("Contents/marker")) }
    var incomingCopy: URL { locations.incomingMaster(madeByProcess: ProcessInfo.processInfo.processIdentifier) }
    var placeForOldMaster: URL { locations.previousMaster(movedByProcess: ProcessInfo.processInfo.processIdentifier) }

    var imageInside: URL {
        home.root.appendingPathComponent("images/good/\(Brave.appFileName)", isDirectory: true)
    }

    var hasNoLeftovers: Bool {
        home.names(in: locations.updateWork).isEmpty
            && home.names(in: locations.master).allSatisfy { !$0.hasPrefix(".") }
    }

    var lockIsFree: Bool {
        guard let lock = try? UpdaterRunLock.take(at: locations.updateRunLock) else { return false }
        lock.release()
        return true
    }

    func text(of file: URL) -> String {
        (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    func statusValue(_ key: String) -> String? {
        let lines = status.split(separator: "\n").map(String.init)
        return lines.first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
    }

    func makeBrave(at app: URL, version: String, build: String, team: String = Brave.teamIdentifier,
                   bundle: String = Brave.bundleIdentifier) throws {
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let facts = ["CFBundleIdentifier": bundle, "CFBundleShortVersionString": version, "CFBundleVersion": build]
        let plist = try PropertyListSerialization.data(fromPropertyList: facts, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        try home.write(team, to: contents.appendingPathComponent("team"))
        try home.write(bundle, to: contents.appendingPathComponent("identifier"))
        try home.write("fake binary \(version)\n", to: contents.appendingPathComponent("MacOS/Brave Browser"))
    }

    func mark(_ app: URL, _ marker: String) throws {
        try home.write("", to: app.appendingPathComponent("Contents/\(marker)"))
    }

    func announce(version: String = announcedVersion, build: String = announcedBuild,
                  address: String = downloadAddress, size: String? = nil) {
        brave.version = version + "\n"
        brave.feed = UpdateScene.feed(listing: [
            UpdateScene.item(version: version, build: build, address: address, size: size ?? String(brave.image.count)),
            UpdateScene.olderItem,
        ])
    }

    func goodDownload() throws {
        try makeBrave(at: imageInside, version: UpdateScene.announcedApp, build: UpdateScene.announcedBuild)
        brave.image = FakeImage.content(holding: "good")
        announce()
    }

    func oldMaster() throws {
        try makeBrave(at: master, version: UpdateScene.oldApp, build: "200.59")
        try home.write("old master", to: master.appendingPathComponent("Contents/marker"))
    }

    func makeUpdate(_ mode: MasterUpdate.Mode = .update, in locations: Locations? = nil) -> MasterUpdate {
        var mac = self.mac
        mac.locations = locations ?? self.locations
        return MasterUpdate(mode: mode, mac: mac, output: sink, stop: stop)
    }

    var sink: Output {
        Output(line: { self.printed.append($0) }, warning: { self.warnings.append($0) },
               downloadProgress: { self.progress.append([$0, $1]) })
    }

    var mac: Mac {
        var mac = home.mac
        mac.userID = userID
        mac.verifier = verifier
        mac.tools = tools
        mac.apps = apps
        mac.fetcher = { [brave] _ in brave }
        mac.now = { self.now }
        mac.wait = { seconds, _ in self.pauses.append(Int(seconds)) }
        mac.freeBytes = { _ in self.freeBytes }
        return mac
    }

    func anotherUpdate(asking brave: Fetcher) -> MasterUpdate {
        var mac = home.mac
        mac.fetcher = { _ in brave }
        mac.tools = FakeMacTools(images: home.root.appendingPathComponent("images", isDirectory: true))
        mac.now = Date.init
        return MasterUpdate(mode: .update, mac: mac, output: .silent, stop: StopRequest())
    }

    func outcome(_ mode: MasterUpdate.Mode = .update) -> UpdateOutcome {
        printed = []
        warnings = []
        return makeUpdate(mode).run()
    }

    func run(_ mode: MasterUpdate.Mode = .update) -> Int32 {
        outcome(mode).code
    }

    static func feed(listing items: [String]) -> String {
        """
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
          <channel>
        \(items.joined(separator: "\n"))
          </channel>
        </rss>
        """
    }

    static func item(version: String, build: String, address: String, size: String) -> String {
        """
            <item>
              <title>Brave-Browser \(build)</title>
              <enclosure url="\(address)" sparkle:version="\(build)" sparkle:shortVersionString="\(version).0" \
        length="\(size)" type="application/octet-stream"/>
              <sparkle:deltas>
                <enclosure url="https://updates-cdn.bravesoftware.com/sparkledelta/x.delta" sparkle:version="\(build)" \
        sparkle:shortVersionString="\(version).0" sparkle:deltaFrom="1.1" length="5"/>
              </sparkle:deltas>
            </item>
        """
    }

    static let olderItem = """
            <item>
              <title>Brave-Browser 192.144</title>
              <enclosure url="https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/192.144/\
        Brave-Browser-arm64.dmg" sparkle:version="192.144" sparkle:shortVersionString="1.92.144.0" length="145648209" \
        type="application/octet-stream"/>
            </item>
        """
}
