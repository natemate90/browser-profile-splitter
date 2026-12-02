import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ChromeProfileTests {
    let scene: ProfileScene
    let profiles: Profiles
    let work: ProfileName
    let blue: IconColour

    init() throws {
        scene = try ProfileScene()
        profiles = scene.profiles
        work = try #require(ProfileName("Work"))
        blue = try #require(IconColour("#3366CC"))
        try scene.makeMaster()
    }

    private var copy: URL { scene.locations.appCopy(of: work, browser: .chrome) }
    private var launcher: URL { scene.locations.launcher(of: work, browser: .chrome) }

    private var registration: [String] {
        let chrome = scene.locations.installedChrome.path
        return ["--register", "--user-store", "--productid=com.google.Chrome", "--version=\(ProfileScene.chromeVersion)",
                "--xcpath=\(chrome)", "--version-path=\(chrome)/Contents/Info.plist", "--version-key=KSVersion"]
    }

    private func addChromeProfile() throws -> AddedProfile {
        try scene.makeInstalledChrome()
        try scene.makeGoogleUpdaterTool()
        return try profiles.add(NewProfile(name: work, browser: .chrome, colour: blue), launcher: scene.launcherProgram)
    }

    private func refusal(_ work: () throws -> Void) -> String? {
        do {
            try work()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func launch() throws -> [Notice] {
        try Launch(profile: work, mode: .startProfile, mac: scene.mac).run()
    }

    @Test func chromeIsOfferedOnlyWhenTheChromeInApplicationsIsSignedByGoogle() throws {
        defer { scene.remove() }
        #expect(try profiles.browsersToChoose() == [.brave])
        try scene.makeChrome(at: scene.locations.installedChrome, version: ProfileScene.chromeVersion, team: "ABCDE12345")
        #expect(try profiles.browsersToChoose() == [.brave])
        try scene.makeInstalledChrome()
        #expect(try profiles.browsersToChoose() == [.brave, .chrome])
    }

    @Test func aChromeProfileGetsAppsNamedAfterChromeAndIsListedAsChrome() throws {
        defer { scene.remove() }
        let added = try addChromeProfile()
        #expect(added.browser == .chrome && added.launcher == launcher && added.reasonTheIconWasNotMade == nil)
        #expect(scene.names(in: scene.locations.appCopies) == ["Chrome Work.app"])
        #expect(InfoPlist.text("CFBundleName", ofApp: launcher) == "Chrome Work")
        #expect(scene.text(of: launcher.appendingPathComponent("Contents/Resources/profile-name")) == "Work")
        let listed = try #require(try profiles.list().first)
        #expect(listed.browser == .chrome && listed.appVersion == ProfileScene.chromeVersion && listed.isComplete)
        #expect(scene.icons.calls.last?.target.lastPathComponent.hasPrefix(".incoming-Work-") == true)
    }

    @Test func aChromeProfileNeedsAGenuineChromeAndLeavesNothingWhenThereIsNone() throws {
        defer { scene.remove() }
        try scene.makeChrome(at: scene.locations.installedChrome, version: ProfileScene.chromeVersion, team: "ABCDE12345")
        #expect(throws: Problem.self) {
            try profiles.add(NewProfile(name: work, browser: .chrome, colour: blue), launcher: scene.launcherProgram)
        }
        #expect(!scene.exists(copy) && !scene.exists(launcher) && !scene.exists(scene.locations.data(of: work)))
    }

    @Test func aNameIsUsedByOneBrowserOnly() throws {
        defer { scene.remove() }
        _ = try addChromeProfile()
        let refusal = refusal { _ = try profiles.add(NewProfile(name: work, colour: blue), launcher: scene.launcherProgram) }
        #expect(refusal?.contains("a profile named \"Work\" already exists") == true)
        #expect(!scene.exists(scene.locations.appCopy(of: work, browser: .brave)))
    }

    @Test func aChromeProfileStartsWithItsOwnDataAndWithoutGooglesUpdateSchedule() throws {
        defer { scene.remove() }
        _ = try addChromeProfile()
        #expect(try launch().isEmpty)
        let start = try #require(scene.apps.starts.last)
        #expect(start.app == copy)
        #expect(start.arguments == ["--user-data-dir=\(scene.locations.data(of: work).path)", "--disable-updater-scheduler"])
    }

    @Test func aNewerChromeInApplicationsReplacesTheCopyAndGooglesUpdaterIsPointedBackAtIt() throws {
        defer { scene.remove() }
        _ = try addChromeProfile()
        let callsAfterAdding = scene.googleUpdaterCalls.count
        try scene.makeInstalledChrome("159.0.8140.1")
        _ = try launch()
        #expect(Version.ofApp(at: copy)?.description == "159.0.8140.1")
        #expect(scene.googleUpdaterCalls.count == callsAfterAdding + 1)
        #expect(scene.googleUpdaterCalls.last?.contains("--version=159.0.8140.1") == true)
        #expect(scene.log.contains("Google's updater now updates \(scene.locations.installedChrome.path), version 159.0.8140.1."))
    }

    @Test func googlesUpdaterIsPointedAtTheChromeInApplicationsWithAnArgumentList() throws {
        defer { scene.remove() }
        try scene.makeInstalledChrome()
        try scene.makeGoogleUpdaterTool()
        let said = scene.mac.googleUpdater.pointAtInstalledChrome()
        #expect(said == "Google's updater now updates \(scene.locations.installedChrome.path), version \(ProfileScene.chromeVersion).")
        #expect(scene.googleUpdaterCalls == [registration])
    }

    @Test func googlesUpdaterIsLeftAloneWithoutChromeOrWithoutGooglesOwnTool() throws {
        defer { scene.remove() }
        try scene.makeGoogleUpdaterTool()
        #expect(scene.mac.googleUpdater.pointAtInstalledChrome().hasPrefix("Google's updater was left as it is: "))
        try scene.makeInstalledChrome()
        try scene.makeGoogleUpdaterTool(team: "ABCDE12345")
        #expect(scene.mac.googleUpdater.pointAtInstalledChrome().hasPrefix("Google's updater was left as it is: "))
        try FileManager.default.removeItem(at: scene.locations.googleUpdaterTool)
        #expect(scene.mac.googleUpdater.pointAtInstalledChrome().hasPrefix("Google's updater was left as it is: "))
        #expect(scene.googleUpdaterCalls.isEmpty)
    }

    @Test func theDailyCheckPointsGooglesUpdaterBackOnlyWhenAChromeProfileExists() throws {
        defer { scene.remove() }
        try scene.makeInstalledChrome()
        try scene.makeGoogleUpdaterTool()
        _ = Updates(mac: scene.mac).updateNow()
        #expect(scene.googleUpdaterCalls.isEmpty)
        _ = try profiles.add(NewProfile(name: work, browser: .chrome, colour: blue), launcher: scene.launcherProgram)
        let callsAfterAdding = scene.googleUpdaterCalls.count
        _ = Updates(mac: scene.mac).updateNow(checkOnly: true)
        #expect(scene.googleUpdaterCalls.count == callsAfterAdding)
        _ = Updates(mac: scene.mac).updateNow()
        #expect(scene.googleUpdaterCalls.count == callsAfterAdding + 1)
        let updateLog = scene.text(of: scene.locations.updateLog) ?? ""
        #expect(updateLog.contains("Google's updater now updates \(scene.locations.installedChrome.path)"))
    }

    @Test func aChromeProfileIsRemovedWithItsOwnAppsAndARunningOneStopsTheRemoval() throws {
        defer { scene.remove() }
        _ = try addChromeProfile()
        scene.apps.running = [copy]
        let stopped = try profiles.removalPlan(for: work, deletingData: false)
        #expect(stopped.subject == .profile(work, .chrome))
        #expect(stopped.reasonsThatStopIt.map(\.sentence) == ["Chrome Work is running. Quit it first."])
        scene.apps.running = []
        let plan = try profiles.removalPlan(for: work, deletingData: false)
        #expect(plan.placesToRemove.contains(launcher) && plan.placesToRemove.contains(copy))
        _ = try profiles.remove(plan, confirmation: nil)
        #expect(!scene.exists(launcher) && !scene.exists(copy) && scene.exists(scene.locations.data(of: work)))
    }

    @Test func theLinkRouterLeavesChromeProfilesOut() throws {
        defer { scene.remove() }
        _ = try addChromeProfile()
        #expect(RouterPlaces(locations: scene.locations).installedProfiles.isEmpty)
    }
}
