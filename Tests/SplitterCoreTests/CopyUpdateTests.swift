import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct CopySourceTests {
    let home: TestHome

    init() throws {
        home = try TestHome()
    }

    private func linkedApp(at place: URL, version: String) throws {
        let elsewhere = home.root.appendingPathComponent("Elsewhere.app", isDirectory: true)
        try home.makeApp(at: elsewhere, version: version)
        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: place, withDestinationURL: elsewhere)
    }

    @Test func findsNoSourceWhenNeitherAppExists() {
        defer { home.remove() }
        #expect(CopySource.newestFirst(of: .brave, in: home.locations).isEmpty)
    }

    @Test func putsTheNewerInstalledBraveFirst() throws {
        defer { home.remove() }
        try home.makeApp(at: home.locations.masterApp, version: "159.1.101.5")
        try home.makeApp(at: home.locations.installedBrave, version: "159.1.101.9")
        let sources = CopySource.newestFirst(of: .brave, in: home.locations)
        #expect(sources.map(\.app) == [home.locations.installedBrave, home.locations.masterApp])
    }

    @Test func prefersTheMasterWhenBothAreEqual() throws {
        defer { home.remove() }
        try home.makeApp(at: home.locations.masterApp, version: "159.1.101.5")
        try home.makeApp(at: home.locations.installedBrave, version: "159.1.101.5")
        #expect(CopySource.newestFirst(of: .brave, in: home.locations).map(\.app)
            == [home.locations.masterApp, home.locations.installedBrave])
    }

    @Test func ignoresAMasterThatIsALink() throws {
        defer { home.remove() }
        try linkedApp(at: home.locations.masterApp, version: "159.1.101.5")
        #expect(CopySource.newestFirst(of: .brave, in: home.locations).isEmpty)
    }

    @Test func ignoresAnInstalledBraveThatIsALink() throws {
        defer { home.remove() }
        try linkedApp(at: home.locations.installedBrave, version: "159.1.101.5")
        #expect(CopySource.newestFirst(of: .brave, in: home.locations).isEmpty)
    }

    @Test func ignoresAMasterWithoutAReadableVersion() throws {
        defer { home.remove() }
        try home.makeApp(at: home.locations.masterApp, version: "unknown")
        #expect(CopySource.newestFirst(of: .brave, in: home.locations).isEmpty)
    }
}

@Suite struct BraveBundleCheckTests {
    let home: TestHome
    let check = BrowserBundleCheck(verifier: TeamFileVerifier())

    init() throws {
        home = try TestHome()
    }

    private var app: URL { home.root.appendingPathComponent("Brave Browser.app", isDirectory: true) }

    @Test func acceptsABundleThatHoldsOnlyItsContents() throws {
        defer { home.remove() }
        try home.makeApp(at: app, version: "159.1.101.5")
        try check.requireGenuine(.brave, at: app)
    }

    @Test func refusesAnExtraEntryInTheTopFolder() throws {
        defer { home.remove() }
        try home.makeApp(at: app, version: "159.1.101.5")
        try home.write("extra", to: app.appendingPathComponent("extra"))
        #expect(throws: Problem.self) { try check.requireGenuine(.brave, at: app) }
    }

    @Test func refusesABundleThatIsALink() throws {
        defer { home.remove() }
        let real = home.root.appendingPathComponent("Real.app", isDirectory: true)
        try home.makeApp(at: real, version: "159.1.101.5")
        try FileManager.default.createSymbolicLink(at: app, withDestinationURL: real)
        #expect(throws: Problem.self) { try check.requireGenuine(.brave, at: app) }
    }

    @Test func refusesAContentsFolderThatIsALink() throws {
        defer { home.remove() }
        let real = home.root.appendingPathComponent("Real.app", isDirectory: true)
        try home.makeApp(at: real, version: "159.1.101.5")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: app.appendingPathComponent("Contents"),
                                                   withDestinationURL: real.appendingPathComponent("Contents"))
        #expect(throws: Problem.self) { try check.requireGenuine(.brave, at: app) }
    }

    @Test func refusesABundleThatFailsItsSignatureCheck() throws {
        defer { home.remove() }
        try home.makeApp(at: app, version: "159.1.101.5", team: "EVILTEAM99")
        #expect(throws: Problem.self) { try check.requireGenuine(.brave, at: app) }
    }
}

@Suite struct CopyUpdaterTests {
    let home: TestHome
    let work: ProfileName
    let icons: RecordingIcons

    init() throws {
        home = try TestHome()
        work = try #require(ProfileName("Work"))
        icons = RecordingIcons(watching: home.locations.appCopy(of: work))
        try home.installProfile(work, version: "158.1.100.59")
    }

    private var master: URL { home.locations.masterApp }

    private func replaceCopy(with app: URL, verifier: TeamFileVerifier = TeamFileVerifier()) -> CopyUpdater.Outcome {
        let updater = CopyUpdater(locations: home.locations, bundleCheck: BrowserBundleCheck(verifier: verifier),
                                  icons: icons, apps: home.mac.apps, googleUpdater: home.mac.googleUpdater,
                                  log: LogFile(home.locations.launcherLog))
        let sources = Version.ofApp(at: app).map { [CopySource(app: app, version: $0)] } ?? []
        return updater.replaceCopy(of: work, withFirstUsableOf: sources, at: home.now)
    }

    private func oldCopyIsUntouched() -> Bool {
        home.copyVersion(of: work) == "158.1.100.59"
            && home.names(in: home.locations.appCopies) == ["Brave Work.app"]
            && home.names(in: home.locations.retiredCopies).isEmpty
    }

    @Test func replacesTheCopyAndLeavesNothingBehind() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        #expect(replaceCopy(with: master) == .replaced)
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(home.names(in: home.locations.appCopies) == ["Brave Work.app"])
        #expect(home.names(in: home.locations.retiredCopies).isEmpty)
        #expect(home.names(in: home.locations.master) == [Brave.appFileName])
        #expect(!home.exists(home.locations.profileCopyLock))
    }

    @Test func keepsTheOldCopyWhenTheSourceFailsItsCheck() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5", team: "EVILTEAM99")
        #expect(replaceCopy(with: master) == .failed)
        #expect(oldCopyIsUntouched())
        #expect(home.launcherLog.contains("failed: the fake signature is not from Brave."))
    }

    @Test func keepsTheOldCopyWhenTheFreshCopyFailsItsCheck() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        #expect(replaceCopy(with: master, verifier: TeamFileVerifier(rejectsFreshCopies: true)) == .failed)
        #expect(oldCopyIsUntouched())
        #expect(icons.calls.isEmpty)
    }

    @Test func refusesASourceThatIsALink() throws {
        defer { home.remove() }
        let real = home.root.appendingPathComponent("Real.app", isDirectory: true)
        try home.makeApp(at: real, version: "159.1.101.5")
        try FileManager.default.createDirectory(at: home.locations.master, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: master, withDestinationURL: real)
        #expect(replaceCopy(with: master) == .failed)
        #expect(oldCopyIsUntouched())
        #expect(home.launcherLog.contains("is a link or not a folder."))
    }

    @Test func refusesASourceWithAnExtraEntryInItsTopFolder() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        try home.write("extra", to: master.appendingPathComponent("extra"))
        #expect(replaceCopy(with: master) == .failed)
        #expect(oldCopyIsUntouched())
        #expect(home.launcherLog.contains("holds more than its Contents folder."))
    }

    @Test func neverDowngrades() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "157.1.99.1")
        #expect(replaceCopy(with: master) == .failed)
        #expect(oldCopyIsUntouched())
        #expect(home.launcherLog.contains("the fresh copy is older than version 158.1.100.59."))
    }

    @Test func keepsTheOldCopyWhenItCannotBeMovedAside() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        try home.write("in the way", to: home.locations.retiredCopies)
        #expect(replaceCopy(with: master) == .failed)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(home.names(in: home.locations.appCopies) == ["Brave Work.app"])
    }

    @Test func putsTheOldCopyBackWhenTheFreshCopyCannotBeMovedIn() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        try home.write("picture", to: home.locations.icon(of: work))
        icons.destroysTheFreshCopy = true
        #expect(replaceCopy(with: master) == .failed)
        #expect(oldCopyIsUntouched())
    }

    @Test func appliesTheStoredIconToTheCheckedFreshCopyBeforeTheSwap() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        try home.write("picture", to: home.locations.icon(of: work))
        #expect(replaceCopy(with: master) == .replaced)
        let call = try #require(icons.calls.first)
        #expect(icons.calls.count == 1)
        #expect(call.picture == home.locations.icon(of: work))
        #expect(call.target == home.incomingCopy(of: work))
        #expect(call.targetTopFolder == ["Contents"])
        #expect(call.liveCopyVersion == "158.1.100.59")
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(home.names(in: home.locations.appCopy(of: work)) == ["Contents", "Icon\r"])
    }

    @Test func anAppHasItsIconWhenItsFolderHoldsTheIconFileOfMacOS() throws {
        defer { home.remove() }
        let copy = home.locations.appCopy(of: work)
        #expect(!WorkspaceIconApplier().hasIcon(copy))
        try home.write("", to: copy.appendingPathComponent("Icon\r"))
        #expect(WorkspaceIconApplier().hasIcon(copy))
    }

    @Test func anAppThatMacOSGaveAnIconHasItsIcon() throws {
        defer { home.remove() }
        let app = home.root.appendingPathComponent("Brave Work.app", isDirectory: true)
        let picture = home.root.appendingPathComponent("picture.png")
        try home.makeApp(at: app, version: "159.1.101.5")
        try TestPicture.png(width: 64, height: 64).write(to: picture)
        try WorkspaceIconApplier().apply(picture, to: app)
        #expect(WorkspaceIconApplier().hasIcon(app))
        try WorkspaceIconApplier().remove(from: app)
        #expect(!WorkspaceIconApplier().hasIcon(app))
        #expect(home.names(in: app) == ["Contents"])
        try WorkspaceIconApplier().remove(from: app)
    }

    @Test func appliesNoIconWhenNoneIsStored() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        #expect(replaceCopy(with: master) == .replaced)
        #expect(icons.calls.isEmpty)
    }

    @Test func aRefusedIconIsLoggedAndDoesNotStopTheUpdate() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        try home.write("picture", to: home.locations.icon(of: work))
        icons.refuses = true
        #expect(replaceCopy(with: master) == .replaced)
        #expect(home.copyVersion(of: work) == "159.1.101.5")
        #expect(home.launcherLog.contains("Could not set the custom icon on \"Work\": the fake icon was refused."))
    }

    @Test func removesLeftoversOfThisProfileFromOtherProcesses() throws {
        defer { home.remove() }
        let otherProfile = try #require(ProfileName("Work-2"))
        let leftover = home.locations.incomingCopy(of: work, madeByProcess: 1)
        let leftoverOfOtherProfile = home.locations.incomingCopy(of: otherProfile, madeByProcess: 1)
        try home.makeApp(at: leftover, version: "1.0")
        try home.makeApp(at: leftoverOfOtherProfile, version: "1.0")
        try home.makeApp(at: master, version: "159.1.101.5")
        #expect(replaceCopy(with: master) == .replaced)
        #expect(!home.exists(leftover))
        #expect(home.exists(leftoverOfOtherProfile))
    }

    @Test func doesNothingWhileAnotherUpdateHoldsTheLock() throws {
        defer { home.remove() }
        try home.makeApp(at: master, version: "159.1.101.5")
        let leftover = home.locations.incomingCopy(of: work, madeByProcess: 1)
        try home.makeApp(at: leftover, version: "1.0")
        try FileManager.default.createDirectory(at: home.locations.profileCopyLock, withIntermediateDirectories: false)
        #expect(replaceCopy(with: master) == .anotherUpdateRuns)
        #expect(home.copyVersion(of: work) == "158.1.100.59")
        #expect(home.exists(leftover))
    }
}

@Suite struct ProfileCopyLockTests {
    @Test func onlyOneHolderAtATime() throws {
        let home = try TestHome()
        defer { home.remove() }
        let lock = try #require(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now))
        #expect(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now) == nil)
        lock.release()
        #expect(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now) != nil)
    }

    @Test func aLockOlderThanTenMinutesIsTakenOver() throws {
        let home = try TestHome()
        defer { home.remove() }
        #expect(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now) != nil)
        #expect(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now.addingTimeInterval(599)) == nil)
        #expect(ProfileCopyLock.take(at: home.locations.profileCopyLock, now: home.now.addingTimeInterval(700)) != nil)
    }
}

@Suite struct LogFileTests {
    @Test func writesOneDatedLinePerMessage() throws {
        let home = try TestHome()
        defer { home.remove() }
        let log = LogFile(home.locations.launcherLog)
        log.record("Update of \"Work\" finished.")
        log.record("Second line.")
        let lines = home.launcherLog.split(separator: "\n").map(String.init)
        try #require(lines.count == 2)
        #expect(lines[0].wholeMatch(of: #/\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} Update of "Work" finished\./#) != nil)
        #expect(lines[1].hasSuffix(" Second line."))
    }
}
