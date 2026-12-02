import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UpdaterRunLockTests {
    let home: TestHome

    init() throws {
        home = try TestHome()
    }

    private var file: URL { home.locations.updateRunLock }

    @Test func onlyOneRunHoldsTheLock() throws {
        defer { home.remove() }
        let first = try #require(try UpdaterRunLock.take(at: file))
        #expect(try UpdaterRunLock.take(at: file) == nil)
        first.release()
        let second = try UpdaterRunLock.take(at: file)
        #expect(second != nil)
        second?.release()
    }

    @Test func keepsTheLockFileAfterTheRun() throws {
        defer { home.remove() }
        try #require(try UpdaterRunLock.take(at: file)).release()
        #expect(Files.isFileNotLink(file))
        let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        #expect((permissions?.intValue ?? 0o777) & 0o077 == 0)
    }

    @Test func refusesALockFileThatIsALink() throws {
        defer { home.remove() }
        let target = home.root.appendingPathComponent("target")
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        #expect(throws: POSIXError.self) { try UpdaterRunLock.take(at: file) }
        #expect(!home.exists(target))
    }

    @Test func cannotBeTakenInAFolderThatDoesNotExist() {
        defer { home.remove() }
        let missing = home.root.appendingPathComponent("missing/update-run.lock")
        #expect(throws: POSIXError.self) { try UpdaterRunLock.take(at: missing) }
    }
}

@Suite struct RotatingLogFileTests {
    @Test func keepsWritingToALogOfExactly512KB() throws {
        let home = try TestHome()
        defer { home.remove() }
        let log = LogFile(home.locations.updateLog, startingAfreshAbove: UpdaterMessages.largestLogSize)
        try home.write(String(repeating: "x", count: UpdaterMessages.largestLogSize), to: log.file)
        log.record("one more line")
        #expect(!home.exists(log.earlierFile))
        #expect((Files.size(of: log.file) ?? 0) > UpdaterMessages.largestLogSize)
        log.record("first line of the new file")
        #expect((Files.size(of: log.earlierFile) ?? 0) > UpdaterMessages.largestLogSize)
        #expect((Files.size(of: log.file) ?? 0) < 100)
    }

    @Test func replacesTheEarlierFileEachTime() throws {
        let home = try TestHome()
        defer { home.remove() }
        let log = LogFile(home.locations.updateLog, startingAfreshAbove: 10)
        try home.write("an older earlier file", to: log.earlierFile)
        log.record("first")
        log.record("second")
        let earlier = try String(contentsOf: log.earlierFile, encoding: .utf8)
        #expect(earlier.hasSuffix(" first\n"))
        #expect(try String(contentsOf: log.file, encoding: .utf8).hasSuffix(" second\n"))
    }

    @Test func theLauncherLogIsNeverMovedAside() throws {
        let home = try TestHome()
        defer { home.remove() }
        let log = LogFile(home.locations.launcherLog)
        try home.write(String(repeating: "x", count: UpdaterMessages.largestLogSize * 2), to: log.file)
        log.record("one more line")
        #expect(!home.exists(log.earlierFile))
    }
}

@Suite struct UpdaterMessagesTests {
    final class Shown {
        var lines: [String] = []
        var warnings: [String] = []
    }

    let home: TestHome
    let shown = Shown()

    init() throws {
        home = try TestHome()
    }

    private func messages(logging: Bool) -> UpdaterMessages {
        let output = Output(line: { [shown] in shown.lines.append($0) },
                            warning: { [shown] in shown.warnings.append($0) }, downloadProgress: { _, _ in })
        return UpdaterMessages(output: output, log: logging ? LogFile(home.locations.updateLog) : nil, now: { [home] in home.now })
    }

    private var log: String { (try? String(contentsOf: home.locations.updateLog, encoding: .utf8)) ?? "" }

    @Test func showsAndLogsWhatItSaysAndWarns() {
        defer { home.remove() }
        let messages = messages(logging: true)
        messages.say("Updated.")
        messages.warn("Warning: something.")
        messages.record("Only for the log.")
        #expect(shown.lines == ["Updated."])
        #expect(shown.warnings == ["Warning: something."])
        let time = Timestamp.readable(home.now)
        #expect(log == "\(time) Updated.\n\(time) Warning: something.\n\(time) Only for the log.\n")
    }

    @Test func cleansWhatItLogsAndCutsItAt300Characters() {
        defer { home.remove() }
        messages(logging: true).record("line one\nline \u{7}two é " + String(repeating: "y", count: 400))
        #expect(log.hasPrefix("\(Timestamp.readable(home.now)) line oneline two  yyy"))
        #expect(log.count == Timestamp.readable(home.now).count + 1 + 300 + 1)
    }

    @Test func warnsThroughTheOutputWhenTheLogCannotBeWritten() throws {
        defer { home.remove() }
        try FileManager.default.createDirectory(at: home.locations.updateLog, withIntermediateDirectories: true)
        messages(logging: true).say("Updated.")
        #expect(shown.lines == ["Updated."])
        #expect(shown.warnings == ["Could not write to \(home.locations.updateLog.path): Updated."])
    }

    @Test func showsButLogsNothingInCheckMode() {
        defer { home.remove() }
        let messages = messages(logging: false)
        messages.say("Check only.")
        messages.warn("Warning: something.")
        #expect(shown.lines == ["Check only."])
        #expect(shown.warnings == ["Warning: something."])
        #expect(!home.exists(home.locations.updateLog))
    }
}

@Suite struct UpdateStatusFormatTests {
    let time = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func writesEveryKeyInTheOrderTheBashUpdaterUses() {
        let status = UpdateStatus(text: "").recording(.ok, "Updated.", at: time, latestVersion: "1.101.5",
                                                      masterVersion: "159.1.101.5")
        let readable = Timestamp.readable(time)
        #expect(status.text == "last_check=\(readable)\nlast_check_epoch=1800000000\nlast_result=ok\n"
            + "last_message=Updated.\nlast_success=\(readable)\nlast_success_epoch=1800000000\nlast_error=\n"
            + "last_error_time=\nlatest_version=1.101.5\nmaster_version=159.1.101.5\n")
    }

    @Test func readsBackWhatItWrote() {
        let written = UpdateStatus(text: "").recording(.network, "could not reach Brave: down.", at: time,
                                                       latestVersion: "", masterVersion: "")
        let read = UpdateStatus(text: written.text)
        #expect(read.result == .network)
        #expect(read.error == "could not reach Brave: down.")
        #expect(read.message == "could not reach Brave: down.")
        #expect(read.lastCheck == 1_800_000_000)
        #expect(read.lastSuccess == 0)
        #expect(read.text == written.text)
    }

    @Test func keepsTheLastSuccessOnFailureAndTheLastErrorOnSuccess() {
        let succeeded = UpdateStatus(text: "").recording(.ok, "fine", at: time, latestVersion: "", masterVersion: "")
        let failed = succeeded.recording(.failed, "refused.", at: time.addingTimeInterval(60), latestVersion: "", masterVersion: "")
        let recovered = failed.recording(.ok, "fine again", at: time.addingTimeInterval(120), latestVersion: "", masterVersion: "")
        #expect(failed.result == .failed)
        #expect(failed.lastSuccess == 1_800_000_000)
        #expect(failed.lastSuccessText == Timestamp.readable(time))
        #expect(recovered.error == "refused.")
        #expect(recovered.text.contains("last_error_time=\(Timestamp.readable(time.addingTimeInterval(60)))\n"))
        #expect(recovered.lastSuccess == 1_800_000_120)
    }

    @Test func aMessageNeverSpillsIntoAnotherLine() {
        let status = UpdateStatus(text: "").recording(.failed, "refused\nlast_result=ok", at: time, latestVersion: "1.101.5\nx=y",
                                                      masterVersion: "")
        let read = UpdateStatus(text: status.text)
        #expect(read.result == .failed)
        #expect(read.error == "refusedlast_result=ok")
        #expect(status.text.split(separator: "\n").count == 10)
    }

    @Test func dropsALastSuccessTimeThatIsNotANumber() {
        let earlier = UpdateStatus(text: "last_success=some day\nlast_success_epoch=12x4\n")
        let status = earlier.recording(.network, "could not reach Brave: down.", at: time, latestVersion: "", masterVersion: "")
        #expect(status.text.contains("last_success=some day\nlast_success_epoch=\n"))
    }

    @Test func knowsNoResultItDoesNotWrite() {
        #expect(UpdateStatus(text: "last_result=fine\n").result == nil)
        #expect(UpdateStatus(text: "").result == nil)
    }

    @Test func replacesTheFileAndLeavesNoDraftBehind() throws {
        let home = try TestHome()
        defer { home.remove() }
        let file = home.locations.updateStatus
        try home.write("last_result=failed\n", to: file)
        let status = UpdateStatus.read(from: file).recording(.ok, "fine", at: time, latestVersion: "", masterVersion: "")
        #expect(status.replace(file))
        #expect(UpdateStatus.read(from: file).result == .ok)
        #expect(home.names(in: home.locations.base) == ["apps.noindex", "data", "update-status"])
        #expect(!status.replace(home.root.appendingPathComponent("missing/update-status")))
    }
}

@Suite struct GatekeeperTests {
    let tools = RecordingTools()
    let app = URL(fileURLWithPath: "/Applications/Brave Browser.app", isDirectory: true)

    private func problem(status: Int32 = 0, _ lines: [String]) -> String? {
        tools.result = ToolResult(exitStatus: status, output: lines.joined(separator: "\n") + "\n")
        return Gatekeeper(tools: tools).problem(with: app)
    }

    @Test func acceptsNotarizedDeveloperIDSoftwareFromBrave() {
        #expect(problem(["\(app.path): accepted", "source=Notarized Developer ID",
                         "origin=Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)"]) == nil)
        #expect(tools.calls == [RecordingTools.Call(tool: URL(fileURLWithPath: "/usr/sbin/spctl"),
                                                    arguments: ["--assess", "--type", "execute", "-vv", app.path])])
    }

    @Test func refusesWhatSpctlRejects() {
        #expect(problem(status: 3, ["\(app.path): rejected", "source=Notarized Developer ID",
                                    "origin=Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)"])
            == "Gatekeeper (spctl did not accept the app)")
    }

    @Test(arguments: [
        ["source=Developer ID", "origin=Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)"],
        ["source=Notarized Developer ID", "origin=Developer ID Application: Someone Else (EVILTEAM99)"],
        ["source=Notarized Developer ID", "origin=Developer ID Application: (KL8N8XSYF4)"],
        ["source=Notarized Developer ID", "origin=Developer ID Application: Brave (KL8N8XSYF4) and more"],
        ["source=Notarized Developer ID", "origin=Apple Development: Brave (KL8N8XSYF4)"],
        ["x source=Notarized Developer ID", "origin=Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)"],
        ["source=Notarized Developer ID"],
        [],
    ])
    func refusesAnAcceptedAppThatIsNotNotarizedSoftwareFromBrave(_ lines: [String]) {
        #expect(problem(lines) == "Gatekeeper (accepted, but not as notarized Developer ID software from Brave)")
    }
}

@Suite struct BraveFactsTests {
    @Test func readsTheFourPartVersionAndTheNumberBraveAnnouncesItAs() throws {
        let version = try #require(BraveVersion("159.1.101.5"))
        #expect(version.description == "159.1.101.5")
        #expect(version.announcedAs == "1.101.5")
    }

    @Test(arguments: ["", "1.101.5", "159.1.101.5.0", "159.1.101.x", "1234567.1.1.1", "159.1.101.5\n", "159..101.5"])
    func refusesOtherShapes(_ text: String) {
        #expect(BraveVersion(text) == nil)
    }

    @Test(arguments: [("201.5", true), ("1.1", true), ("201", false), ("201.5.1", false), ("", false), ("a.b", false),
                      ("1234567.1", false)])
    func knowsAValidBuildNumber(_ text: String, _ isValid: Bool) {
        #expect(Brave.isBuildNumber(text) == isValid)
    }

    @Test func buildsTheOneDownloadAddressOfABuild() {
        #expect(Brave.downloadAddress(ofBuild: "201.5") == UpdateScene.downloadAddress)
    }

    @Test func readsAProfileNameOnlyFromAnAppNameWithTheFixedStart() {
        let brave = Browser.brave
        #expect(brave.profile(namedBy: "Brave Client A.app")?.text == "Client A")
        #expect(brave.profile(namedBy: "Brave Work.app").map(brave.appFileName) == "Brave Work.app")
        #expect(brave.profile(namedBy: "Brave .app") == nil)
        #expect(brave.profile(namedBy: "Brave Work") == nil)
        #expect(brave.profile(namedBy: "Other Work.app") == nil)
        #expect(brave.profile(namedBy: "Chrome Work.app") == nil)
        #expect(brave.profile(namedBy: "Brave bad_name.app") == nil)
        #expect(Browser.chrome.profile(namedBy: "Chrome Client A.app")?.text == "Client A")
        #expect(Browser.chrome.profile(namedBy: "Brave Work.app") == nil)
    }
}
