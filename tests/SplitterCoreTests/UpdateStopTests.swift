import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UpdateStopTests {
    let scene: UpdateScene

    init() throws {
        scene = try UpdateScene()
        try scene.goodDownload()
        try scene.oldMaster()
    }

    private var home: TestHome { scene.home }

    private func expectACleanStop(bySignal signal: Int32, at place: SourceLocation = #_sourceLocation) {
        #expect(scene.run() == 128 + signal, sourceLocation: place)
        #expect(scene.masterMarker == "old master", sourceLocation: place)
        #expect(scene.masterVersion == UpdateScene.oldApp, sourceLocation: place)
        #expect(masterPassesEveryCheck, sourceLocation: place)
        #expect(scene.tools.imagesStillAttached == 0, sourceLocation: place)
        #expect(scene.hasNoLeftovers, sourceLocation: place)
        #expect(home.names(in: scene.locations.master) == [Brave.appFileName], sourceLocation: place)
        #expect(scene.statusValue("last_result") == "failed", sourceLocation: place)
        #expect(scene.statusValue("last_error") == "the updater was stopped before it finished (signal \(signal)).",
                sourceLocation: place)
        #expect(scene.output.contains("Failed: the updater was stopped before it finished (signal \(signal))."),
                sourceLocation: place)
        #expect(scene.lockIsFree, sourceLocation: place)
    }

    private var silentMessages: UpdaterMessages {
        UpdaterMessages(output: Output(line: { _ in }, warning: { _ in }, downloadProgress: { _, _ in }),
                        log: nil, now: Date.init)
    }

    private var masterPassesEveryCheck: Bool {
        let check = MasterCheck(verifier: TeamFileVerifier(), gatekeeper: Gatekeeper(tools: scene.tools),
                                messages: silentMessages)
        if case .genuine = check.verdict(on: scene.master, as: .installedMaster) { return true }
        return false
    }

    @Test func aStopBeforeAnythingIsAskedChangesNothing() {
        defer { home.remove() }
        scene.stop.request(bySignal: SIGTERM)
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.brave.requests.isEmpty)
    }

    @Test func aStopBetweenTheTwoQuestionsToBraveEndsTheRun() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in stop.request(bySignal: SIGHUP) }
        expectACleanStop(bySignal: SIGHUP)
        #expect(scene.brave.requests.count == 1)
    }

    @Test func aStopDuringTheDownloadLeavesTheOldMasterAndNothingElse() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] address in
            if address.pathExtension == "dmg" { stop.request(bySignal: SIGTERM) }
        }
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.tools.imageActions.isEmpty)
    }

    @Test func aStopAfterTheImageIsAttachedDetachesIt() {
        defer { home.remove() }
        scene.tools.afterRunning = { [stop = scene.stop] call in
            if call.arguments.first == "attach" { stop.request(bySignal: SIGINT) }
        }
        expectACleanStop(bySignal: SIGINT)
        #expect(scene.tools.imageActions == ["attach", "detach"])
        #expect(!scene.output.contains("passes every check. It is"))
    }

    @Test func aStopJustBeforeTheSwapLeavesTheOldMasterInPlace() {
        defer { home.remove() }
        scene.verifier.afterVerifying = { [scene] code in
            if code == scene.incomingCopy { scene.stop.request(bySignal: SIGTERM) }
        }
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func aSecondSignalDoesNotChangeTheFirst() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in
            stop.request(bySignal: SIGINT)
            stop.request(bySignal: SIGTERM)
        }
        expectACleanStop(bySignal: SIGINT)
    }

    @Test func theSwapItselfIsNotInterrupted() throws {
        defer { home.remove() }
        let masterFolder = MasterFolder(locations: scene.locations, messages: silentMessages)
        try scene.makeBrave(at: masterFolder.placeForIncomingCopy, version: UpdateScene.announcedApp, build: "201.5")
        scene.stop.request(bySignal: SIGTERM)
        try masterFolder.replaceMaster(with: masterFolder.placeForIncomingCopy)
        #expect(scene.masterVersion == UpdateScene.announcedApp)
        #expect(home.names(in: scene.locations.master) == [Brave.appFileName])
    }

    @Test func aStopInCheckModeWritesNothing() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in stop.request(bySignal: SIGTERM) }
        #expect(scene.run(.checkOnly) == 143)
        #expect(!home.exists(scene.locations.updateStatus))
        #expect(!home.exists(scene.locations.updateLog))
        #expect(scene.masterMarker == "old master")
    }

    @Test func aRunAfterAStoppedOneUpdatesAsUsual() {
        defer { home.remove() }
        scene.tools.afterRunning = { [stop = scene.stop] call in
            if call.arguments.first == "attach" { stop.request(bySignal: SIGTERM) }
        }
        #expect(scene.run() == 143)
        let next = MasterUpdate(
            mode: .update, locations: scene.locations, fetcher: scene.brave, verifier: TeamFileVerifier(),
            tools: FakeMacTools(images: home.root.appendingPathComponent("images", isDirectory: true)), apps: RecordingApps(),
            system: UpdaterSystem(userID: getuid(), now: Date.init, pause: { _ in }, freeBytes: { _ in 800_000_000_000 }),
            output: Output(line: { _ in }, warning: { _ in }, downloadProgress: { _, _ in }), stop: StopRequest())
        #expect(next.run() == 0)
        #expect(scene.masterVersion == UpdateScene.announcedApp)
        #expect(scene.statusValue("last_result") == "ok")
    }
}

@Suite struct StopRequestTests {
    @Test func nothingIsStoppedUntilASignalAsksForIt() throws {
        let stop = StopRequest()
        try stop.check()
        try stop.pause(seconds: 0)
        var workRan = false
        try stop.cancelling(with: {}) { workRan = true }
        #expect(workRan)
    }

    @Test func aRequestEndsAWaitAtOnce() {
        let stop = StopRequest()
        let started = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { stop.request(bySignal: SIGTERM) }
        #expect(throws: StopRequested(signal: SIGTERM)) { try stop.pause(seconds: 45) }
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func aRequestCancelsTheWorkThatIsUnderWay() {
        let stop = StopRequest()
        let cancelled = DispatchSemaphore(value: 0)
        #expect(throws: StopRequested(signal: SIGHUP)) {
            try stop.cancelling(with: { cancelled.signal() }) {
                DispatchQueue.global().async { stop.request(bySignal: SIGHUP) }
                cancelled.wait()
            }
        }
    }

    @Test func workStartedAfterARequestIsCancelledAtOnce() {
        let stop = StopRequest()
        stop.request(bySignal: SIGINT)
        var cancellations = 0
        #expect(throws: StopRequested(signal: SIGINT)) {
            try stop.cancelling(with: { cancellations += 1 }) {}
        }
        #expect(cancellations == 1)
    }
}
