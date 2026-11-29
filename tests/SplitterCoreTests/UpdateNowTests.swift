import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UpdateNowTests {
    let scene: UpdateScene

    init() throws {
        scene = try UpdateScene()
        try scene.goodDownload()
    }

    private var home: TestHome { scene.home }
    private var updates: Updates { Updates(mac: scene.mac, output: scene.sink) }

    @Test func saysWhichVersionItUpdatedToAndThenThatThereIsNothingToDo() throws {
        defer { home.remove() }
        try scene.oldMaster()
        #expect(updates.updateNow(checkOnly: true) == .updateAvailable(version: UpdateScene.announcedVersion))
        #expect(scene.masterMarker == "old master")
        #expect(updates.updateNow() == .updated(to: UpdateScene.announcedApp))
        #expect(updates.updateNow() == .nothingToDo(master: UpdateScene.announcedApp))
        #expect(updates.updateNow(checkOnly: true) == .nothingToDo(master: UpdateScene.announcedApp))
    }

    @Test func reportsProgressAndMessagesThroughTheOneSink() throws {
        defer { home.remove() }
        var messages: [OperationMessage] = []
        let updates = Updates(mac: scene.mac, output: Output(sendingTo: { messages.append($0) }))
        #expect(updates.updateNow() == .updated(to: UpdateScene.announcedApp))
        let size = scene.brave.image.count
        #expect(messages.contains(.downloaded(bytes: size, of: size)))
        #expect(messages.contains(.note("Updated. The master is now Brave \(UpdateScene.announcedApp).")))
    }

    @Test func aFailureIsATypedReasonAndNeverAnExitCode() throws {
        defer { home.remove() }
        scene.brave.failuresBeforeAnswering = 99
        let unreachable = updates.updateNow()
        guard case .failed(.couldNotReachBrave(let reason)) = unreachable else {
            Issue.record("expected an unreachable Brave, got \(unreachable)")
            return
        }
        #expect(reason.hasPrefix("versions.brave.com gave no answer after several tries"))
        scene.brave.failuresBeforeAnswering = 0
        scene.freeBytes = 10
        #expect(updates.updateNow() == .failed(.failed("less than 3 GB is free on the disk. Nothing was downloaded.")))
        scene.userID = 0
        #expect(updates.updateNow() == .failed(.refusedToStart("this must not run as root.")))
    }

    @Test func aStopFromTheCallerEndsItAsStopped() throws {
        defer { home.remove() }
        let stop = StopRequest()
        scene.brave.beforeAnswering = { _ in stop.request() }
        #expect(updates.updateNow(stop: stop) == .failed(.stopped))
        #expect(UpdateFailure.stopped.sentence == "The update was stopped before it finished.")
    }

    @Test func anotherRunInProgressIsItsOwnOutcome() throws {
        defer { home.remove() }
        try FileManager.default.createDirectory(at: scene.locations.base, withIntermediateDirectories: true)
        let held = try #require(try UpdaterRunLock.take(at: scene.locations.updateRunLock))
        defer { held.release() }
        #expect(updates.updateNow() == .anotherRunIsInProgress)
    }
}
