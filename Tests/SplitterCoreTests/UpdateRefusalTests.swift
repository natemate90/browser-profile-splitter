import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct UpdateRefusalTests {
    let scene: UpdateScene

    init() throws {
        scene = try UpdateScene()
        try scene.goodDownload()
        try scene.oldMaster()
    }

    private var home: TestHome { scene.home }
    private var hdiutil: URL { URL(fileURLWithPath: "/usr/bin/hdiutil") }

    private func expectRefusal(naming reason: String, at place: SourceLocation = #_sourceLocation) {
        #expect(scene.run() == 1, sourceLocation: place)
        #expect(scene.output.contains("Failed: "), sourceLocation: place)
        #expect(scene.output.contains(reason), "\(scene.output)", sourceLocation: place)
        #expect(scene.masterMarker == "old master", sourceLocation: place)
        #expect(scene.masterVersion == UpdateScene.oldApp, sourceLocation: place)
        #expect(scene.status.contains("last_result=failed"), sourceLocation: place)
        #expect(scene.status.contains(reason), "\(scene.status)", sourceLocation: place)
        #expect(scene.log.contains(reason), sourceLocation: place)
        #expect(scene.hasNoLeftovers, sourceLocation: place)
        #expect(home.names(in: scene.locations.master) == [Brave.appFileName], sourceLocation: place)
        #expect(scene.tools.imagesStillAttached == 0, sourceLocation: place)
    }

    private func expectRefusalBeforeAnyDownload(naming reason: String, at place: SourceLocation = #_sourceLocation) {
        expectRefusal(naming: reason, at: place)
        #expect(scene.brave.imageRequests == 0, sourceLocation: place)
        #expect(scene.tools.calls.allSatisfy { $0.tool != hdiutil }, sourceLocation: place)
    }

    private func item(version: String = UpdateScene.announcedVersion, build: String = UpdateScene.announcedBuild,
                      address: String = UpdateScene.downloadAddress, size: String = "27") -> String {
        UpdateScene.item(version: version, build: build, address: address, size: size)
    }

    @Test func refusesAVersionAnswerThatIsNotANumber() throws {
        defer { home.remove() }
        let planted = home.root.appendingPathComponent("planted")
        scene.brave.version = "1.101.5; touch \(planted.path) $(touch \(planted.path))\n"
        expectRefusalBeforeAnyDownload(naming: "versions.brave.com did not answer with a version number.")
        #expect(!home.exists(planted))
        #expect(scene.brave.requests.count == 1)
    }

    @Test(arguments: ["", "1.101", "1.101.5.0", "v1.101.5", "1.101.5\r\n", " 1.101.5", "123456.1.1", "１.101.5"])
    func refusesOtherVersionAnswers(_ answer: String) {
        defer { home.remove() }
        scene.brave.version = answer
        expectRefusalBeforeAnyDownload(naming: "versions.brave.com did not answer with a version number.")
    }

    @Test func refusesAVersionAnswerLargerThan64Bytes() {
        defer { home.remove() }
        scene.brave.version = String(repeating: "1", count: 65)
        expectRefusalBeforeAnyDownload(naming: "versions.brave.com did not answer with a version number.")
        #expect(scene.pauses.isEmpty)
    }

    @Test func refusesAFeedThatDoesNotListTheAnnouncedVersion() {
        defer { home.remove() }
        scene.brave.feed = UpdateScene.feed(listing: [UpdateScene.olderItem])
        expectRefusalBeforeAnyDownload(naming: "Brave's update feed does not list version 1.101.5 exactly once")
    }

    @Test func refusesAFeedThatListsTheAnnouncedVersionTwice() {
        defer { home.remove() }
        scene.brave.feed = UpdateScene.feed(listing: [item(), UpdateScene.olderItem, item()])
        expectRefusalBeforeAnyDownload(naming: "Brave's update feed does not list version 1.101.5 exactly once")
    }

    @Test func refusesAFeedThatListsTheVersionOnceWithAndOnceWithoutTheLastZero() {
        defer { home.remove() }
        let withoutZero = item().replacingOccurrences(of: "shortVersionString=\"1.101.5.0\"", with: "shortVersionString=\"1.101.5\"")
        scene.brave.feed = UpdateScene.feed(listing: [item(), withoutZero])
        expectRefusalBeforeAnyDownload(naming: "exactly once")
    }

    @Test func ignoresDownloadsOutsideTheItemsOfTheFeed() {
        defer { home.remove() }
        let onlyAsDelta = item().replacingOccurrences(of: "<enclosure url=\"\(UpdateScene.downloadAddress)\"", with: "<other")
        scene.brave.feed = UpdateScene.feed(listing: [onlyAsDelta])
        expectRefusalBeforeAnyDownload(naming: "exactly once")
    }

    @Test(arguments: ["this is not a feed", "<rss><channel><item>", ""])
    func refusesAFeedThatIsNotWellFormed(_ feed: String) {
        defer { home.remove() }
        scene.brave.feed = feed
        expectRefusalBeforeAnyDownload(naming: "exactly once")
    }

    @Test func refusesAFeedThatDeclaresEntities() {
        defer { home.remove() }
        let declaration = "<!DOCTYPE rss [<!ENTITY build \"201.5\">]>\n<rss"
        scene.brave.feed = UpdateScene.feed(listing: [item()]).replacingOccurrences(of: "<rss", with: declaration)
        expectRefusalBeforeAnyDownload(naming: "exactly once")
    }

    @Test func refusesAFeedThatTakesItsBuildNumberFromAFileOnThisMac() throws {
        defer { home.remove() }
        let file = home.root.appendingPathComponent("build-number")
        try home.write("201.5", to: file)
        let declaration = "<!DOCTYPE rss [<!ENTITY build SYSTEM \"file://\(file.path)\">]>\n<rss"
        let feed = UpdateScene.feed(listing: [item()]).replacingOccurrences(of: "<rss", with: declaration)
        scene.brave.feed = feed.replacingOccurrences(of: "sparkle:version=\"201.5\"", with: "sparkle:version=\"&build;\"")
        expectRefusalBeforeAnyDownload(naming: "exactly once")
    }

    @Test func refusesAFeedLargerThanAllowed() {
        defer { home.remove() }
        scene.brave.feed += String(repeating: " ", count: BraveServers.largestFeed)
        expectRefusalBeforeAnyDownload(naming: "Brave's update feed is larger than allowed.")
        #expect(scene.pauses.isEmpty)
    }

    @Test(arguments: ["", "201", "201.5.1", "abc", "201.5 ", "1234567.5"])
    func refusesAFeedWithoutAValidBuildNumber(_ build: String) {
        defer { home.remove() }
        scene.brave.feed = UpdateScene.feed(listing: [item(build: build)])
        expectRefusalBeforeAnyDownload(naming: "Brave's update feed gives no valid build number for version 1.101.5.")
    }

    @Test(arguments: ["", "0", "027", "12ab", "-5", "1073741825", "9999999999999"])
    func refusesAFeedWithoutAValidSize(_ size: String) {
        defer { home.remove() }
        scene.brave.feed = UpdateScene.feed(listing: [item(size: size)])
        expectRefusalBeforeAnyDownload(naming: "Brave's update feed gives no valid size for the disk image, or it is over the limit.")
    }

    @Test(arguments: [
        "https://example.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg",
        "http://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com.example.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com@example.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.6/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/../201.5/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg?x=1",
        "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg ",
        "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable/201.5/Brave-Browser-arm64.dmg",
        "https://updates-cdn.bravesoftware.com:8443/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg",
        "",
    ])
    func refusesADownloadAddressOffTheFixedPattern(_ address: String) {
        defer { home.remove() }
        scene.announce(address: address)
        expectRefusalBeforeAnyDownload(naming: "the download address in Brave's update feed is not the expected address "
            + "on updates-cdn.bravesoftware.com.")
    }

    @Test func refusesADownloadSmallerThanAnnounced() {
        defer { home.remove() }
        scene.announce(size: "999")
        expectRefusal(naming: "check failed: download size (got \(scene.brave.image.count) bytes, Brave announced 999).")
        #expect(scene.tools.imageActions.isEmpty)
        #expect(scene.brave.imageRequests == 1)
    }

    @Test func refusesADownloadLargerThanAnnouncedWithoutTryingAgain() {
        defer { home.remove() }
        scene.announce(size: "5")
        expectRefusal(naming: "check failed: download size (got more than 5 bytes, Brave announced 5).")
        #expect(scene.tools.imageActions.isEmpty)
        #expect(scene.brave.imageRequests == 1)
        #expect(scene.pauses.isEmpty)
    }

    @Test func refusesAnImageSignedByAnotherTeamBeforeItIsOpened() {
        defer { home.remove() }
        scene.brave.image = FakeImage.content(holding: "good", team: "EVILTEAM99")
        scene.announce()
        expectRefusal(naming: "check failed: disk image signature (the image is not signed by Brave's team KL8N8XSYF4 "
            + "and notarized). It was not opened.")
        #expect(scene.tools.imageActions.isEmpty)
        #expect(scene.log.contains("The signature check of the disk image said: the fake image signature is not from Brave."))
    }

    @Test func refusesAnImageThatIsNotNotarizedBeforeItIsOpened() {
        defer { home.remove() }
        scene.brave.image = FakeImage.content(holding: "good", extraFacts: ["notarized=no"])
        scene.announce()
        expectRefusal(naming: "check failed: disk image signature")
        #expect(scene.tools.imageActions.isEmpty)
    }

    @Test func refusesAnImageWhoseSignatureNamesAnotherTeamBeforeItIsOpened() {
        defer { home.remove() }
        scene.brave.image = FakeImage.content(holding: "good", extraFacts: ["signer=EVILTEAM99"])
        scene.announce()
        expectRefusal(naming: "check failed: disk image signature")
        #expect(scene.tools.imageActions.isEmpty)
    }

    @Test func checksTheImageSignatureBeforeTheImageIsAttached() throws {
        defer { home.remove() }
        var imageActionsWhenTheImageWasChecked: [String]?
        scene.verifier.afterVerifying = { [tools = scene.tools] code in
            if code.pathExtension == "dmg" { imageActionsWhenTheImageWasChecked = tools.imageActions }
        }
        #expect(scene.run() == 0)
        #expect(imageActionsWhenTheImageWasChecked == [])
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func checksEachThingOnceAgainstItsOwnRequirement() throws {
        defer { home.remove() }
        #expect(scene.run() == 0)
        let incoming = scene.incomingCopy.lastPathComponent
        #expect(scene.verifier.checks == [
            WatchedVerifier.Check(code: Brave.appFileName, requirement: Brave.notarizedApp),
            WatchedVerifier.Check(code: Brave.diskImageFileName, requirement: Brave.notarizedDiskImage),
            WatchedVerifier.Check(code: Brave.appFileName, requirement: Brave.notarizedApp),
            WatchedVerifier.Check(code: incoming, requirement: Brave.notarizedApp),
        ])
    }

    @Test func attachesTheImageReadOnlyWithoutShowingIt() throws {
        defer { home.remove() }
        #expect(scene.run() == 0)
        let attach = try #require(scene.tools.calls.first { $0.arguments.first == "attach" })
        let detach = try #require(scene.tools.calls.last { $0.arguments.first == "detach" })
        let mountPoint = attach.arguments[6]
        #expect(attach.tool == hdiutil)
        #expect(attach.arguments.prefix(6) == ["attach", "-readonly", "-nobrowse", "-noautoopen", "-quiet", "-mountpoint"])
        #expect(mountPoint.hasPrefix(scene.locations.updateWork.path + "/work."))
        #expect(mountPoint.hasSuffix("/mnt"))
        #expect(attach.arguments[7] == String(mountPoint.dropLast(3)) + "Brave-Browser-arm64.dmg")
        #expect(detach == RecordingTools.Call(tool: hdiutil, arguments: ["detach", mountPoint, "-quiet"]))
    }

    @Test func refusesAnImageThatMacOSCannotOpen() {
        defer { home.remove() }
        scene.tools.refusesToAttach = true
        expectRefusal(naming: "check failed: disk image (macOS could not open the downloaded image).")
    }

    @Test func refusesAnAppInTheImageThatIsALink() throws {
        defer { home.remove() }
        let elsewhere = home.root.appendingPathComponent("elsewhere/\(Brave.appFileName)", isDirectory: true)
        try FileManager.default.createDirectory(at: elsewhere.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: scene.imageInside, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: scene.imageInside, withDestinationURL: elsewhere)
        expectRefusal(naming: "the downloaded Brave was refused. Failed checks: app folder (it is a link or not a folder).")
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func refusesAnImageWithoutTheAppUnderItsFixedName() throws {
        defer { home.remove() }
        let renamed = scene.imageInside.deletingLastPathComponent().appendingPathComponent("Brave.app", isDirectory: true)
        try FileManager.default.moveItem(at: scene.imageInside, to: renamed)
        expectRefusal(naming: "app folder (it is a link or not a folder)")
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func refusesAnAppWhoseInfoPlistIsALink() throws {
        defer { home.remove() }
        let plist = scene.imageInside.appendingPathComponent("Contents/Info.plist")
        let elsewhere = home.root.appendingPathComponent("Info.plist")
        try FileManager.default.moveItem(at: plist, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: plist, withDestinationURL: elsewhere)
        expectRefusal(naming: "app folder (its Info.plist is missing or is a link)")
    }

    @Test func refusesAnAppWhoseContentsFolderIsALink() throws {
        defer { home.remove() }
        let contents = scene.imageInside.appendingPathComponent("Contents", isDirectory: true)
        let elsewhere = home.root.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.moveItem(at: contents, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: contents, withDestinationURL: elsewhere)
        expectRefusal(naming: "app folder (its Info.plist is missing or is a link)")
    }

    @Test func refusesAnAppWithMoreThanContentsInItsTopFolder() throws {
        defer { home.remove() }
        try home.write("extra", to: scene.imageInside.appendingPathComponent("extra"))
        expectRefusal(naming: "app folder (it holds more than its Contents folder)")
    }

    @Test func refusesAnAppThatGatekeeperDoesNotAcceptAsNotarized() throws {
        defer { home.remove() }
        try scene.mark(scene.imageInside, "not-notarized")
        expectRefusal(naming: "Gatekeeper (spctl did not accept the app)")
        #expect(scene.output.contains("code signature (it is broken, or it is not Brave's notarized Developer ID signature)"))
        let assessment = try #require(scene.tools.calls.first { $0.tool.path == "/usr/sbin/spctl" })
        #expect(assessment.arguments.prefix(4) == ["--assess", "--type", "execute", "-vv"])
        #expect(assessment.arguments.count == 5)
    }

    @Test func refusesAnAppWithABrokenSignature() throws {
        defer { home.remove() }
        try scene.mark(scene.imageInside, "bad-signature")
        expectRefusal(naming: "Failed checks: code signature (it is broken, or it is not Brave's notarized Developer ID signature).")
        #expect(scene.log.contains("The signature check of"))
        #expect(scene.log.contains("said: the fake signature is not from Brave."))
    }

    @Test func refusesAnAppSignedByAnotherTeam() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: UpdateScene.announcedApp, build: UpdateScene.announcedBuild,
                            team: "EVILTEAM99")
        expectRefusal(naming: "team id (it is not KL8N8XSYF4)")
        #expect(scene.output.contains("Gatekeeper (accepted, but not as notarized Developer ID software from Brave)"))
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func refusesAnAppWhoseInfoPlistNamesAnotherBundleIDThoughItsSignatureNamesBrave() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: UpdateScene.announcedApp, build: UpdateScene.announcedBuild,
                            bundle: "com.example.Browser")
        try home.write(Brave.bundleIdentifier, to: scene.imageInside.appendingPathComponent("Contents/identifier"))
        #expect(scene.verifier.signer(of: scene.imageInside)?.identifier == Brave.bundleIdentifier)
        expectRefusal(naming: "Failed checks: bundle id (it is not com.brave.Browser).")
    }

    @Test func refusesAnAppWhoseSignatureNamesAnotherBundleIDThoughItsInfoPlistNamesBrave() throws {
        defer { home.remove() }
        try home.write("com.example.Browser", to: scene.imageInside.appendingPathComponent("Contents/identifier"))
        #expect(InfoPlist.text("CFBundleIdentifier", ofApp: scene.imageInside) == Brave.bundleIdentifier)
        expectRefusal(naming: "Failed checks: bundle id (it is not com.brave.Browser).")
    }

    @Test func refusesAnImageHoldingAnEqualVersionThoughAHigherOneWasAnnounced() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: "158.1.100.59", build: "200.59")
        expectRefusal(naming: "no downgrade (the app is 158.1.100.59, the master already is 158.1.100.59)")
        #expect(scene.output.contains("version (the app is 158.1.100.59 build 200.59, announced was 1.101.5 build 201.5)"))
    }

    @Test func refusesAnImageHoldingALowerVersion() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: "150.1.90.1", build: "190.1")
        expectRefusal(naming: "no downgrade (the app is 150.1.90.1, the master already is 158.1.100.59)")
    }

    @Test func refusesAnAppWithTheAnnouncedVersionButAnotherBuildNumber() throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: UpdateScene.announcedApp, build: "201.6")
        expectRefusal(naming: "version (the app is 159.1.101.5 build 201.6, announced was 1.101.5 build 201.5)")
    }

    @Test(arguments: [("159.1.101", "201.5"), ("159.1.101.5", "2015"), ("159.1.101.5-beta", "201.5"), ("", "")])
    func refusesAnAppWhoseVersionNumbersCannotBeRead(_ version: String, _ build: String) throws {
        defer { home.remove() }
        try scene.makeBrave(at: scene.imageInside, version: version, build: build)
        expectRefusal(naming: "version (the app's version numbers cannot be read)")
    }

    @Test func refusesACopyThatWasDamagedAfterItLeftTheImage() {
        defer { home.remove() }
        scene.verifier.fake.rejectsFreshCopies = true
        expectRefusal(naming: "the copy of the downloaded Brave was refused. Failed checks: code signature")
        #expect(scene.output.contains("The app in the disk image passes every check. It is 159.1.101.5."))
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func detachesTheImageWhenTheAppCannotBeCopiedOut() throws {
        defer { home.remove() }
        let master = scene.locations.master
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: master.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: master.path) }
        expectRefusal(naming: "could not copy the app out of the disk image.")
        #expect(scene.tools.imageActions == ["attach", "detach"])
    }

    @Test func putsTheOldMasterBackWhenTheNewOneCannotBeMovedIn() {
        defer { home.remove() }
        scene.verifier.afterVerifying = { [scene] code in
            if code == scene.incomingCopy { try? FileManager.default.removeItem(at: code) }
        }
        expectRefusal(naming: "could not put the new master in place. The old master was put back.")
        #expect(scene.tools.imageActions == ["attach", "detach"])
        #expect(scene.lockIsFree)
    }

    @Test func saysSoWhenThereWasNoOldMasterToPutBack() throws {
        defer { home.remove() }
        try FileManager.default.removeItem(at: scene.master)
        scene.verifier.afterVerifying = { [scene] code in
            if code == scene.incomingCopy { try? FileManager.default.removeItem(at: code) }
        }
        #expect(scene.run() == 1)
        #expect(scene.statusValue("last_error") == "could not put the new master in place.")
        #expect(home.names(in: scene.locations.master).isEmpty)
        #expect(scene.hasNoLeftovers)
    }

    @Test func keepsTheOldMasterWhenItCannotBeMovedAside() throws {
        defer { home.remove() }
        scene.tools.afterRunning = { [scene] call in
            guard call.arguments.first == "attach" else { return }
            try? scene.home.write("in the way", to: scene.placeForOldMaster.appendingPathComponent("in the way"))
        }
        #expect(scene.run() == 1)
        #expect(scene.statusValue("last_error") == "could not move the old master aside. It is still in place.")
        #expect(scene.masterMarker == "old master")
        #expect(scene.masterVersion == UpdateScene.oldApp)
        #expect(!home.exists(scene.incomingCopy))
        #expect(scene.tools.imagesStillAttached == 0)
        scene.tools.afterRunning = { _ in }
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == UpdateScene.announcedApp)
        #expect(scene.hasNoLeftovers)
    }

    @Test func refusesWhenTheWorkFolderCannotBeMade() throws {
        defer { home.remove() }
        try home.write("in the way", to: scene.locations.updateWork)
        expectRefusalBeforeAnyDownload(naming: "could not create folders under \(scene.locations.base.path).")
    }

    @Test func refusesWhenAPrivateTempFolderCannotBeMade() throws {
        defer { home.remove() }
        let work = scene.locations.updateWork
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o500])
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: work.path) }
        expectRefusalBeforeAnyDownload(naming: "could not create a private temp folder.")
    }

    @Test func refusesToDownloadWithLessThan3GBFree() {
        defer { home.remove() }
        scene.freeBytes = MasterReplacement.leastFreeBytes - 1
        expectRefusalBeforeAnyDownload(naming: "less than 3 GB is free on the disk. Nothing was downloaded.")
        scene.freeBytes = nil
        expectRefusalBeforeAnyDownload(naming: "less than 3 GB is free on the disk. Nothing was downloaded.")
    }

    @Test func keepsTheWorkFolderAndWarnsWhenTheImageCannotBeDetached() throws {
        defer { home.remove() }
        scene.tools.refusesToDetach = true
        #expect(scene.run() == 0)
        #expect(scene.masterVersion == UpdateScene.announcedApp)
        #expect(scene.log.contains("Warning: the disk image at"))
        #expect(scene.log.contains("could not be unmounted."))
        #expect(home.names(in: scene.locations.updateWork).count == 1)
        #expect(scene.tools.calls.suffix(2).map(\.arguments.last) == ["-quiet", "-quiet"])
        #expect(scene.tools.calls.last?.arguments.contains("-force") == true)
        scene.tools.refusesToDetach = false
        #expect(scene.run() == 0)
        #expect(scene.hasNoLeftovers)
    }
}
