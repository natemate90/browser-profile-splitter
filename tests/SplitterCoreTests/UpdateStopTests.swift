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
        #expect(scene.outcome() == .failed(.stopped), sourceLocation: place)
        #expect(scene.masterMarker == "old master", sourceLocation: place)
        #expect(scene.masterVersion == UpdateScene.oldApp, sourceLocation: place)
        #expect(masterPassesEveryCheck, sourceLocation: place)
        #expect(scene.tools.imagesStillAttached == 0, sourceLocation: place)
        #expect(scene.hasNoLeftovers, sourceLocation: place)
        #expect(home.names(in: scene.locations.master) == [Brave.appFileName], sourceLocation: place)
        #expect(scene.statusValue("last_result") == "failed", sourceLocation: place)
        #expect(scene.statusValue("last_error") == "the updater was stopped before it finished.",
                sourceLocation: place)
        #expect(scene.output.contains("Failed: the updater was stopped before it finished."),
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
        scene.stop.request()
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.brave.requests.isEmpty)
    }

    @Test func aStopBetweenTheTwoQuestionsToBraveEndsTheRun() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in stop.request() }
        expectACleanStop(bySignal: SIGHUP)
        #expect(scene.brave.requests.count == 1)
    }

    @Test func aStopDuringTheDownloadLeavesTheOldMasterAndNothingElse() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] address in
            if address.pathExtension == "dmg" { stop.request() }
        }
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.tools.imageActions.isEmpty)
    }

    @Test func aStopAfterTheImageIsAttachedDetachesIt() {
        defer { home.remove() }
        scene.tools.afterRunning = { [stop = scene.stop] call in
            if call.arguments.first == "attach" { stop.request() }
        }
        expectACleanStop(bySignal: SIGINT)
        #expect(scene.tools.imageActions == ["attach", "detach"])
        #expect(!scene.output.contains("passes every check. It is"))
    }

    @Test func aStopJustBeforeTheSwapLeavesTheOldMasterInPlace() {
        defer { home.remove() }
        scene.verifier.afterVerifying = { [scene] code in
            if code == scene.incomingCopy { scene.stop.request() }
        }
        expectACleanStop(bySignal: SIGTERM)
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func aSecondSignalDoesNotChangeTheFirst() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in
            stop.request()
            stop.request()
        }
        expectACleanStop(bySignal: SIGINT)
    }

    @Test func theSwapItselfIsNotInterrupted() throws {
        defer { home.remove() }
        let masterFolder = MasterFolder(locations: scene.locations, messages: silentMessages)
        try scene.makeBrave(at: masterFolder.placeForIncomingCopy, version: UpdateScene.announcedApp, build: "201.5")
        scene.stop.request()
        try masterFolder.replaceMaster(with: masterFolder.placeForIncomingCopy)
        #expect(scene.masterVersion == UpdateScene.announcedApp)
        #expect(home.names(in: scene.locations.master) == [Brave.appFileName])
    }

    @Test func aStopInCheckModeWritesNothing() {
        defer { home.remove() }
        scene.brave.beforeAnswering = { [stop = scene.stop] _ in stop.request() }
        #expect(scene.run(.checkOnly) == 143)
        #expect(!home.exists(scene.locations.updateStatus))
        #expect(!home.exists(scene.locations.updateLog))
        #expect(scene.masterMarker == "old master")
    }

    @Test func aRunAfterAStoppedOneUpdatesAsUsual() {
        defer { home.remove() }
        scene.tools.afterRunning = { [stop = scene.stop] call in
            if call.arguments.first == "attach" { stop.request() }
        }
        #expect(scene.run() == 143)
        #expect(scene.anotherUpdate(asking: scene.brave).run().code == 0)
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
        OwnThread.run(after: 0.1) { stop.request() }
        #expect(throws: StopRequested()) { try stop.pause(seconds: 45) }
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func aRequestCancelsTheWorkThatIsUnderWay() {
        let stop = StopRequest()
        let cancelled = DispatchSemaphore(value: 0)
        #expect(throws: StopRequested()) {
            try stop.cancelling(with: { cancelled.signal() }) {
                OwnThread.run(after: 0) { stop.request() }
                cancelled.wait()
            }
        }
    }

    @Test func workStartedAfterARequestIsCancelledAtOnce() {
        let stop = StopRequest()
        stop.request()
        var cancellations = 0
        #expect(throws: StopRequested()) {
            try stop.cancelling(with: { cancellations += 1 }) {}
        }
        #expect(cancellations == 1)
    }
}
