import Foundation
import Testing
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct MacBraveSystemTests {
    let scene: RouterScene
    let work: BraveCopy

    init() throws {
        scene = try RouterScene()
        work = try scene.makeProfile("Work")
        try scene.makePlainBrave()
    }

    private func system(_ arguments: [pid_t: [String]]) -> MacBraveSystem {
        MacBraveSystem(places: scene.places, processArguments: FixedProcessArguments(byProcess: arguments))
    }

    @Test func aProfileCopyRunningItsOwnDataIsThatProfile() throws {
        defer { scene.remove() }
        let own = ["Brave Browser", "--user-data-dir=" + (work.dataPath ?? ""), "--disable-brave-update"]
        #expect(system([201: own]).running(201, from: work.appPath) == RunningBrave(pid: 201, copy: work))
    }

    @Test func aProfileCopyRunningOtherDataIsLeftOut() throws {
        defer { scene.remove() }
        let stray = ["Brave Browser", "--user-data-dir=" + scene.locations.home.path + "/Brave-Browser",
                     "--no-startup-window"]
        let system = system([202: stray, 203: ["Brave Browser"]])
        #expect(system.running(202, from: work.appPath) == nil)
        #expect(system.running(203, from: work.appPath) == nil)
        #expect(system.running(204, from: work.appPath) == nil)
    }

    @Test func thePlainBraveNeedsNoDataFolder() throws {
        defer { scene.remove() }
        #expect(system([:]).running(205, from: scene.plainBrave.appPath) == RunningBrave(pid: 205, copy: scene.plainBrave))
    }
}
