import Foundation
import Testing
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

final class FakeBraveSystem: BraveSystem {
    struct Start: Equatable {
        let app: String
        let arguments: [String]
    }

    var running: [RunningBrave] = []
    var frontmostProcess: pid_t?
    var permissions: [OSStatus] = [noErr]
    var sendResult = SendResult.sent
    var startProblem: String?
    var comesForward = true
    private(set) var starts: [Start] = []
    private(set) var sent: [String] = []
    private(set) var permissionQuestions: [Bool] = []
    private(set) var frontmostQuestions = 0
    private(set) var broughtForward: [pid_t] = []

    func runningBraves() -> [RunningBrave] {
        running
    }

    func stillRuns(_ brave: LiveBrave) -> RunningBrave? {
        running.first { $0.live == brave }
    }

    func frontmost(among wanted: Set<pid_t>) -> pid_t? {
        frontmostQuestions += 1
        return frontmostProcess
    }

    func permissionToSendEvents(asking: Bool) -> OSStatus {
        permissionQuestions.append(asking)
        return permissions.count > 1 ? permissions.removeFirst() : permissions[0]
    }

    func sendGetURL(_ text: String, to pid: pid_t) -> SendResult {
        sent.append("\(pid) \(text)")
        return sendResult
    }

    func start(_ app: URL, arguments: [String]) -> String? {
        starts.append(Start(app: app.path, arguments: arguments))
        return startProblem
    }

    func bringForward(_ pid: pid_t) -> Bool {
        broughtForward.append(pid)
        return comesForward
    }
}

@MainActor
@Suite struct RouterTests {
    let scene: RouterScene
    let system = FakeBraveSystem()
    let router: Router
    let work: RunningBrave
    let personal: RunningBrave

    init() throws {
        scene = try RouterScene()
        router = Router(places: scene.places, system: system, screen: FakeSwitcherScreen(),
                        clipboard: FakeLinkClipboard(), inBackground: { $0() })
        work = RunningBrave(pid: 101, copy: try scene.makeProfile("Work"))
        personal = RunningBrave(pid: 102, copy: try scene.makeProfile("Personal"))
        try scene.writeSetting("switcher-seconds", "0\n")
    }

    private var lastClick: String { scene.text(of: scene.places.lastClick) ?? "" }
    private var consentNeeded: OSStatus { OSStatus(errAEEventWouldRequireUserConsent) }

    private func outcome(afterClicking link: String = "https://example.com/page?secret=1") -> String {
        router.accept(link)
        let fields = lastClick.split(separator: " ").map(String.init)
        return fields.first { $0.hasPrefix("outcome=") }.map { String($0.dropFirst("outcome=".count)) } ?? ""
    }

    @Test func aLinkGoesToTheOnlyRunningBraveAsAnEvent() {
        defer { scene.remove() }
        system.running = [work]
        #expect(outcome() == "sent-front-yes")
        #expect(system.sent == ["101 https://example.com/page?secret=1"] && system.broughtForward == [101])
        #expect(lastClick.hasSuffix(" link=https://example.com copy=\"Brave Work\" found=only-one-running way=1 "
            + "outcome=sent-front-yes picked=none rule=none\n"))
        #expect(system.starts.isEmpty && system.permissionQuestions == [false])
    }

    @Test func theBraveUsedLastWinsOverTheFrontmostOne() {
        defer { scene.remove() }
        system.running = [work, personal]
        system.frontmostProcess = work.pid
        router.noteUse(of: personal)
        router.accept("https://example.com")
        #expect(system.sent == ["102 https://example.com"] && system.frontmostQuestions == 0)
        #expect(lastClick.contains(" copy=\"Brave Personal\" found=record "))
    }

    @Test func withoutARecordTheFrontmostIsAsked() {
        defer { scene.remove() }
        system.running = [work, personal]
        system.frontmostProcess = personal.pid
        router.accept("https://example.com")
        #expect(system.sent == ["102 https://example.com"] && lastClick.contains(" found=lsappinfo "))
    }

    @Test func aRecordedBraveThatQuitIsPassedOver() {
        defer { scene.remove() }
        router.noteUse(of: personal)
        system.running = [work]
        router.accept("https://example.com")
        #expect(system.sent == ["101 https://example.com"] && lastClick.contains(" found=only-one-running "))
    }

    @Test func everyWayAHandoverCanEndHasItsOutcomeText() {
        defer { scene.remove() }
        system.running = [work]
        system.comesForward = false
        #expect(outcome() == "sent-front-no")
        system.sendResult = .noAnswer
        #expect(outcome() == "sent-no-answer-in-3s-front-no")
        system.comesForward = true
        #expect(outcome() == "sent-no-answer-in-3s-front-yes")
        system.sendResult = .failed(-1708)
        #expect(outcome() == "way1-error--1708-started-front-yes")
        #expect(lastClick.contains(" way=2 "))
        system.startProblem = "open-error-256"
        #expect(outcome() == "way1-error--1708-failed-open-error-256")
        system.startProblem = nil
        system.permissions = [OSStatus(-1743)]
        #expect(outcome() == "way1-not-allowed--1743-started-front-yes")
        system.comesForward = false
        #expect(outcome() == "way1-not-allowed--1743-started-front-no")
    }

    @Test func consentIsAskedOnceItIsNeededAndTheOutcomeSaysSo() {
        defer { scene.remove() }
        system.running = [work]
        system.permissions = [consentNeeded, noErr]
        #expect(outcome() == "asked-sent-front-yes")
        #expect(system.permissionQuestions == [false, true])
        system.permissions = [consentNeeded, OSStatus(-1743), OSStatus(-1743)]
        #expect(outcome() == "asked-way1-not-allowed--1743-started-front-yes")
    }

    @Test func startingAProfileNamesItsDataFolderTurnsOffBravesUpdaterAndPutsTheLinkAfterTwoDashes() {
        defer { scene.remove() }
        system.running = [work]
        system.sendResult = .failed(-600)
        router.accept("https://example.com/a")
        #expect(system.starts == [FakeBraveSystem.Start(
            app: work.copy.appPath,
            arguments: ["--user-data-dir=\(scene.locations.data(of: try! scene.name("Work")).path)",
                        "--disable-brave-update", "--", "https://example.com/a"])])
    }

    @Test func withNoBraveRunningTheLastUsedProfileIsStarted() throws {
        defer { scene.remove() }
        try scene.writeSetting("last-used", personal.copy.appPath + "\n")
        #expect(outcome(afterClicking: "https://example.com/a") == "started")
        #expect(system.starts.first?.app == personal.copy.appPath && system.sent.isEmpty)
        #expect(lastClick.contains(" copy=\"Brave Personal\" found=saved-file way=start "))
        system.startProblem = "open-no-answer-in-15s"
        #expect(outcome() == "failed-open-no-answer-in-15s")
    }

    @Test func theRegularBraveIsStartedWithoutADataFolderArgument() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.locations.appCopies)
        try scene.makePlainBrave()
        router.accept("https://example.com/a")
        #expect(system.starts == [FakeBraveSystem.Start(app: scene.locations.installedBrave.path,
                                                        arguments: ["--", "https://example.com/a"])])
        #expect(lastClick.contains(" copy=\"Brave Browser\" found=plain-brave way=start outcome=started "))
    }

    @Test func withNoBraveAtAllTheClickIsLoggedAsFailed() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.locations.appCopies)
        #expect(outcome() == "failed-no-brave-found")
        #expect(lastClick.contains(" copy=\"-\" found=none way=none ") && system.starts.isEmpty)
    }

    @Test func aLinkThatIsNotAWebOrFileLinkIsDroppedAndOnlyItsSchemeIsLogged() {
        defer { scene.remove() }
        system.running = [work]
        #expect(outcome(afterClicking: "mailto:someone@example.com") == "dropped-not-http-https-or-file")
        #expect(lastClick.contains(" link=mailto: copy=\"-\" found=- way=none ") && !lastClick.contains("someone"))
        #expect(system.sent.isEmpty && system.starts.isEmpty)
    }

    @Test func theLogNeverHoldsThePathOrTheQueryOfALink() {
        defer { scene.remove() }
        system.running = [work]
        router.accept("https://example.com/private/page?token=secret")
        let log = scene.text(of: scene.places.log) ?? ""
        #expect(log.contains(" link=https://example.com ") && !log.contains("private") && !log.contains("secret"))
        #expect(Router.coffeeAddress == "https://buymeacoffee.com/natemate90")
    }
}
