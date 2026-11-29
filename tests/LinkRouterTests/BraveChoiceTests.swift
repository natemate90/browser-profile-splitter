import Foundation
import Testing
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct BraveCopyTests {
    let router: RouterScene

    init() throws {
        router = try RouterScene()
    }

    private var places: RouterPlaces { router.places }
    private var appCopies: String { router.locations.appCopies.path }

    @Test func aProfileIsUsableWhenItsAppCopyAndItsOwnDataFolderExist() throws {
        defer { router.remove() }
        let work = try router.makeProfile("Work")
        #expect(BraveCopy.usable(work.appPath, in: places) == work)
        #expect(work.label == "Brave Work" && work.shortName == "Work")
        #expect(BraveCopy.usable(work.appPath + "/", in: places) == work)
        #expect(BraveCopy.usable(appCopies + "/../apps.noindex/Brave Work.app", in: places) == work)
        #expect(BraveCopy.named(try router.name("Work"), in: places) == work)
    }

    @Test func theRegularBraveIsUsableWithoutADataFolder() throws {
        defer { router.remove() }
        #expect(BraveCopy.usable(router.locations.installedBrave.path, in: places) == nil)
        try router.makePlainBrave()
        let plain = try #require(BraveCopy.usable(router.locations.installedBrave.path, in: places))
        #expect(plain == router.plainBrave && plain.shortName == "Brave" && plain.label == "Brave Browser")
    }

    @Test(arguments: ["relative/Brave Work.app", "/elsewhere/Brave Work.app", "apps/Work.app", "apps/Brave Work.txt",
                      "apps/Brave ../Work.app", "apps/Brave Work.app/Contents", "apps/Brave Lab.app", "apps/Brave No Data.app",
                      "apps/Brave Linked.app"])
    func anythingElseIsNotUsable(_ path: String) throws {
        defer { router.remove() }
        try router.makeProfile("Work")
        try router.scene.makeBrave(at: router.locations.appCopies.appendingPathComponent("Work.app"), version: "1.2.3")
        try router.scene.makeBrave(at: router.locations.appCopies.appendingPathComponent("Brave No Data.app"), version: "1.2.3")
        try router.scene.makeBrave(at: router.locations.appCopies.appendingPathComponent("Brave Linked.app"), version: "1.2.3")
        try FileManager.default.createSymbolicLink(at: router.locations.profileData.appendingPathComponent("Linked"),
                                                   withDestinationURL: router.scene.outside)
        let full = path.hasPrefix("apps/") ? appCopies + "/" + path.dropFirst(5) : path
        #expect(BraveCopy.usable(full, in: places) == nil)
    }

    @Test func installedCopiesComeSortedByNameWithoutRegardToCase() throws {
        defer { router.remove() }
        for name in ["work", "Client A", "Personal", "lab"] { try router.makeProfile(name) }
        try router.scene.write("x", to: router.locations.appCopies.appendingPathComponent("notes.txt"))
        try router.scene.makeBrave(at: router.locations.appCopies.appendingPathComponent("Brave No Data.app"), version: "1")
        #expect(BraveCopy.installed(in: places).map(\.shortName) == ["Client A", "lab", "Personal", "work"])
    }

    @Test func theOrderFilePutsItsNamesFirstAndSkipsWhatItCannotUse() throws {
        defer { router.remove() }
        for name in ["Work", "Client A", "Personal", "Lab"] { try router.makeProfile(name) }
        try router.writeSetting("order", "personal\n../Lab\nUnknown\n  Work  \nPersonal\n")
        #expect(BraveCopy.installed(in: places).map(\.shortName) == ["Personal", "Work", "Client A", "Lab"])
    }
}

@Suite struct BraveToUseTests {
    let router: RouterScene

    init() throws {
        router = try RouterScene()
    }

    private var places: RouterPlaces { router.places }
    private let first = LiveBrave(pid: 101, appPath: "/apps/Brave Work.app")
    private let second = LiveBrave(pid: 102, appPath: "/apps/Brave Personal.app")
    private let third = LiveBrave(pid: 103, appPath: "/apps/Brave Lab.app")

    @Test func withNoBraveRunningThereIsNothingToChooseAmong() {
        defer { router.remove() }
        #expect(BraveToUse.amongRunning([], frontmost: { _ in 101 }, lastUsed: { "x" }) == nil)
    }

    @Test func theOnlyRunningBraveIsUsedWithoutAskingFurther() throws {
        defer { router.remove() }
        var asked = 0
        let choice = try #require(BraveToUse.amongRunning([first], frontmost: { _ in asked += 1; return nil },
                                                          lastUsed: { asked += 1; return nil }))
        #expect(choice.brave == first && choice.found == "only-one-running" && asked == 0)
    }

    @Test func amongSeveralTheFrontmostWins() throws {
        defer { router.remove() }
        var wanted: Set<pid_t> = []
        let choice = try #require(BraveToUse.amongRunning([first, second, third],
                                                          frontmost: { wanted = $0; return 102 }, lastUsed: { third.appPath }))
        #expect(choice.brave == second && choice.found == "lsappinfo" && wanted == [101, 102, 103])
    }

    @Test func withoutAFrontmostAnswerTheSavedPathWins() throws {
        defer { router.remove() }
        let choice = try #require(BraveToUse.amongRunning([first, second, third], frontmost: { _ in nil },
                                                          lastUsed: { third.appPath }))
        #expect(choice.brave == third && choice.found == "saved-file")
        let stranger = try #require(BraveToUse.amongRunning([first, second], frontmost: { _ in 999 },
                                                            lastUsed: { second.appPath }))
        #expect(stranger.brave == second && stranger.found == "saved-file")
    }

    @Test func withNothingElseTheFirstRunningIsUsed() throws {
        defer { router.remove() }
        let choice = try #require(BraveToUse.amongRunning([first, second], frontmost: { _ in nil },
                                                          lastUsed: { "/apps/Brave Gone.app" }))
        #expect(choice.brave == first && choice.found == "first-running")
    }

    @Test func withNoneRunningTheLastUsedThenTheDefaultProfileThenTheRegularBraveIsStarted() throws {
        defer { router.remove() }
        #expect(BraveToUse.whenNoneRuns(in: places) == nil)
        try router.makePlainBrave()
        #expect(BraveToUse.whenNoneRuns(in: places)?.found == "plain-brave")
        #expect(BraveToUse.whenNoneRuns(in: places)?.copy == router.plainBrave)
        let work = try router.makeProfile("Work")
        let personal = try router.makeProfile("Personal")
        try router.writeSetting("default-copy", "Work\n")
        #expect(BraveToUse.whenNoneRuns(in: places)?.copy == work)
        #expect(BraveToUse.whenNoneRuns(in: places)?.found == "default-copy-file")
        try router.writeSetting("last-used", personal.appPath + "\n")
        #expect(BraveToUse.whenNoneRuns(in: places)?.copy == personal)
        #expect(BraveToUse.whenNoneRuns(in: places)?.found == "saved-file")
    }

    @Test func aSavedPathOrDefaultNameThatIsNoLongerUsableIsPassedOver() throws {
        defer { router.remove() }
        try router.makePlainBrave()
        let work = try router.makeProfile("Work")
        try router.writeSetting("last-used", "/elsewhere/Brave Work.app\n")
        try router.writeSetting("default-copy", "Gone\n")
        #expect(BraveToUse.whenNoneRuns(in: places)?.found == "plain-brave")
        try router.writeSetting("default-copy", "../Work\n")
        #expect(BraveToUse.whenNoneRuns(in: places)?.found == "plain-brave")
        try router.writeSetting("default-copy", "Work\n")
        #expect(BraveToUse.whenNoneRuns(in: places)?.copy == work)
    }
}

@Suite struct TrackerTests {
    let router: RouterScene

    init() throws {
        router = try RouterScene()
    }

    private func brave(_ pid: pid_t, _ name: String) -> LiveBrave {
        LiveBrave(pid: pid, appPath: "/apps/Brave \(name).app")
    }

    @Test func theNewestLiveRecordIsFoundAndDeadOnesArePassedOver() {
        defer { router.remove() }
        let tracker = Tracker(places: router.places)
        #expect(tracker.newestLive { $0 } == nil)
        tracker.note(brave(1, "Work"))
        tracker.note(brave(2, "Personal"))
        tracker.note(brave(1, "Work"))
        var checked: [pid_t] = []
        let found = tracker.newestLive { record -> LiveBrave? in
            checked.append(record.pid)
            return record.pid == 2 ? record : nil
        }
        #expect(found == brave(2, "Personal") && checked == [1, 2])
    }

    @Test func writesTheLastUsedPathWhenItChanges() throws {
        defer { router.remove() }
        let tracker = Tracker(places: router.places)
        tracker.note(brave(1, "Work"))
        #expect(router.text(of: router.places.lastUsed) == "/apps/Brave Work.app\n")
        #expect(router.scene.permissions(of: router.places.lastUsed) == 0o600)
        #expect(router.scene.permissions(of: router.places.folder) == 0o700)
        try FileManager.default.removeItem(at: router.places.lastUsed)
        tracker.note(brave(1, "Work"))
        #expect(!router.scene.exists(router.places.lastUsed))
        tracker.note(brave(2, "Personal"))
        #expect(router.text(of: router.places.lastUsed) == "/apps/Brave Personal.app\n")
    }

    @Test func keepsSixteenRecordsAtMost() {
        defer { router.remove() }
        let tracker = Tracker(places: router.places)
        (1...20).forEach { tracker.note(brave(pid_t($0), "Work")) }
        var seen: [pid_t] = []
        _ = tracker.newestLive { record -> LiveBrave? in
            seen.append(record.pid)
            return nil
        }
        #expect(seen == Array((5...20).reversed()).map { pid_t($0) })
    }
}

@Suite struct FrontmostBraveTests {
    @Test func readsSerialNumbersAndTheProcessNumberFromWhatLsappinfoPrints() {
        let list = "ASN:0x0-0x1b01b-\"Finder\": ASN:0x0-0x2c02c-\"Brave Browser\": other ASN:0xAB-0xcd:"
        #expect(FrontmostBrave.serialNumbers(in: list) == ["ASN:0x0-0x1b01b", "ASN:0x0-0x2c02c", "ASN:0xAB-0xcd"])
        #expect(FrontmostBrave.serialNumbers(in: "nothing here").isEmpty)
        #expect(FrontmostBrave.processNumber(in: "\"pid\"=4242\n") == 4242)
        #expect(FrontmostBrave.processNumber(in: "\"pid\" = 17") == 17)
        #expect(FrontmostBrave.processNumber(in: "\"name\"=\"x\"") == nil)
    }
}
