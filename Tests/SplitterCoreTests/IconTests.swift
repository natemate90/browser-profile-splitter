import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct IconColourTests {
    @Test(arguments: ["#3366CC", "#3366cc", "#000000", "#FFFFFF"])
    func acceptsSixHexDigitsAfterAHash(_ text: String) {
        #expect(IconColour(text)?.text == text)
    }

    @Test(arguments: ["3366CC", "#3366C", "#3366CCC", "blue", "", "#33 6CC", "#GGGGGG", "#3366CC\n"])
    func refusesEverythingElse(_ text: String) {
        #expect(IconColour(text) == nil)
    }

    @Test func givesItsThreeParts() throws {
        let colour = try #require(IconColour("#3366CC"))
        #expect(colour.red == 0.2 && colour.green == 0.4 && colour.blue == 0.8)
    }

    @Test func storesAndReadsBackTheColourOfAProfile() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        let file = scene.root.appendingPathComponent("Work.colour")
        try #require(IconColour("#3366CC")).store(in: file)
        #expect(scene.text(of: file) == "#3366CC\n")
        #expect(IconColour.stored(in: file)?.text == "#3366CC")
    }

    @Test func readsNoColourFromALinkOrFromOtherText() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        let real = scene.root.appendingPathComponent("real.colour")
        let link = scene.root.appendingPathComponent("link.colour")
        try scene.write("#3366CC\n", to: real)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try scene.write("blue\n", to: scene.root.appendingPathComponent("other.colour"))
        #expect(IconColour.stored(in: link) == nil)
        #expect(IconColour.stored(in: scene.root.appendingPathComponent("other.colour")) == nil)
        #expect(IconColour.stored(in: scene.root.appendingPathComponent("missing.colour")) == nil)
    }
}

@Suite struct IconLabelTests {
    @Test(arguments: ["Work", "Client A", "A", "123456789012", "Lab-2"])
    func acceptsLettersDigitsSpacesAndDashesUpTo12Characters(_ text: String) {
        #expect(IconLabel(text)?.text == text)
    }

    @Test(arguments: ["", "1234567890123", " Work", "-Work", "Wörk", "Work!", "Far too long a label"])
    func refusesEverythingElse(_ text: String) {
        #expect(IconLabel(text) == nil)
    }

    @Test(arguments: [("Work", "Work"), ("Client A and a long tail", "Client A and"), ("Client-Name- 123", "Client-Name"),
                      ("Abcdefghijk X", "Abcdefghijk")])
    func theUsualLabelIsTheStartOfTheNameWithoutASpaceOrDashAtItsEnd(_ name: String, _ label: String) throws {
        let profile = try #require(ProfileName(name))
        #expect(IconLabel(startOf: profile).text == label)
        #expect(IconLabel(IconLabel(startOf: profile).text) != nil)
    }
}

@Suite struct IconPainterTests {
    let colour: IconColour
    let label: IconLabel

    init() throws {
        colour = try #require(IconColour("#3366CC"))
        label = try #require(IconLabel("Work"))
    }

    private func painted(_ original: CGImage, logo: CGImage? = nil) throws -> PixelCanvas {
        let picture = try IconPainter.picture(from: original, colour: colour, label: label, logo: logo)
        let canvas = try PixelCanvas(side: IconPainter.side)
        canvas.draw(picture)
        return canvas
    }

    private func braveLikeIcon() throws -> CGImage {
        try TestPicture.image(width: 1024, height: 1024, colour: TestPicture.orange, margin: 100)
    }

    private func isClose(_ pixel: Pixel, to red: Int, _ green: Int, _ blue: Int, within slack: Int = 3) -> Bool {
        abs(Int(pixel.red) - red) <= slack && abs(Int(pixel.green) - green) <= slack && abs(Int(pixel.blue) - blue) <= slack
    }

    @Test func bravesOrangeBecomesTheChosenColour() throws {
        let canvas = try painted(braveLikeIcon())
        #expect(isClose(canvas.pixel(column: 512, row: 300), to: 0x33, 0x66, 0xCC))
        #expect(canvas.width == 1024 && canvas.height == 1024)
    }

    @Test func whiteGreyAndClearPixelsKeepTheirColour() throws {
        let greyColour = CGColor(srgbRed: 0.6, green: 0.6, blue: 0.6, alpha: 1)
        let grey = try TestPicture.image(width: 1024, height: 1024, colour: greyColour, margin: 100)
        let canvas = try painted(grey)
        #expect(isClose(canvas.pixel(column: 512, row: 300), to: 153, 153, 153))
        #expect(canvas.pixel(column: 10, row: 10).alpha == 0)
    }

    @Test func theLabelSitsOnADarkBandAcrossTheBottomOfTheShape() throws {
        let canvas = try painted(braveLikeIcon())
        let band = (700..<924).flatMap { row in (100..<924).map { canvas.pixel(column: $0, row: row) } }
        let dark = band.filter { isClose($0, to: 20, 28, 46, within: 30) }.count
        let white = band.filter { isClose($0, to: 255, 255, 255, within: 12) }.count
        #expect(isClose(canvas.pixel(column: 110, row: 900), to: 20, 28, 46, within: 30))
        #expect(isClose(canvas.pixel(column: 512, row: 600), to: 0x33, 0x66, 0xCC))
        #expect(dark > band.count / 2)
        #expect(white > 2_000)
        #expect(canvas.pixel(column: 10, row: 1_000).alpha == 0)
    }

    @Test func aLogoSitsOnAWhiteTileAtTheBottomRightAndTheLabelIsLeftOut() throws {
        let logo = try TestPicture.image(width: 200, height: 200, colour: CGColor(srgbRed: 0, green: 0.5, blue: 0, alpha: 1))
        let canvas = try painted(braveLikeIcon(), logo: logo)
        #expect(isClose(canvas.pixel(column: 110, row: 900), to: 0x33, 0x66, 0xCC))
        #expect(isClose(canvas.pixel(column: 710, row: 710), to: 0, 128, 0, within: 6))
        #expect(isClose(canvas.pixel(column: 710, row: 548), to: 255, 255, 255, within: 6))
        #expect(isClose(canvas.pixel(column: 300, row: 800), to: 0x33, 0x66, 0xCC))
    }

    @Test func aLogoIsTrimmedToItsInk() throws {
        let canvas = try PixelCanvas(width: 300, height: 200)
        canvas.context.setFillColor(TestPicture.white)
        canvas.context.fill(canvas.whole)
        canvas.context.setFillColor(TestPicture.blue)
        canvas.context.fill(CGRect(x: 50, y: 60, width: 100, height: 40))
        let trimmed = try IconPainter.trimmed(canvas.picture())
        #expect(trimmed.width == 100 && trimmed.height == 40)
    }

    @Test func anAllWhiteOrClearLogoIsRefused() throws {
        let white = try TestPicture.image(width: 50, height: 50, colour: TestPicture.white)
        let clear = try TestPicture.image(width: 50, height: 50, colour: CGColor(gray: 0, alpha: 0))
        #expect(throws: Problem.self) { try IconPainter.trimmed(white) }
        #expect(throws: Problem.self) { try IconPainter.trimmed(clear) }
    }

    @Test func anEmptyPictureIsPaintedWithoutLabelOrLogo() throws {
        let clear = try TestPicture.image(width: 64, height: 64, colour: CGColor(gray: 0, alpha: 0))
        let canvas = try painted(clear)
        #expect(canvas.bounds { $0.alpha > 0 }.isEmpty)
    }
}

@Suite struct TintTests {
    @Test(arguments: [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), (0.984, 0.329, 0.169), (0.2, 0.4, 0.8),
                      (0.5, 0.5, 0.5), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0), (0.9, 0.1, 0.6)])
    func aColourSurvivesTheTripThroughHueSaturationAndValue(_ red: Double, _ green: Double, _ blue: Double) {
        let back = HueSaturationValue(red: red, green: green, blue: blue).redGreenBlue
        #expect(abs(back.red - red) < 0.000_001 && abs(back.green - green) < 0.000_001 && abs(back.blue - blue) < 0.000_001)
    }

    @Test func aPixelLosesItsOpacityAndGetsItBack() {
        let pixel = Pixel(red: 100, green: 50, blue: 25, alpha: 128)
        #expect(StraightColour(withoutOpacityOf: pixel).pixel(withAlpha: 128) == pixel)
        #expect(abs(StraightColour(withoutOpacityOf: pixel).red - 100.0 / 128.0) < 0.000_001)
    }

    @Test func aColourMovesTowardsAnotherByAShare() {
        let start = StraightColour(red: 0, green: 0.5, blue: 1)
        let moved = start.moved(towards: StraightColour(red: 1, green: 0.5, blue: 0), by: 0.25)
        #expect(moved.red == 0.25 && moved.green == 0.5 && moved.blue == 0.75)
    }

    @Test func aHalfClearOrangePixelIsTintedAndStaysHalfClear() throws {
        let tint = Tint(try #require(IconColour("#3366CC")))
        let tinted = tint.tinted(Pixel(red: 125, green: 42, blue: 22, alpha: 128))
        #expect(tinted.alpha == 128)
        #expect(abs(Int(tinted.red) - 26) <= 2 && abs(Int(tinted.green) - 51) <= 2 && abs(Int(tinted.blue) - 102) <= 2)
    }

    @Test func aPixelWithHardlyAnyColourIsNotTinted() throws {
        let tint = Tint(try #require(IconColour("#3366CC")))
        let nearlyGrey = Pixel(red: 200, green: 196, blue: 192, alpha: 255)
        #expect(tint.tinted(nearlyGrey) == nearlyGrey)
    }
}

@Suite struct IconFileTests {
    private func sizes(in bytes: Data) throws -> [String] {
        let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "com.apple.icns")
        return (0..<CGImageSourceGetCount(source)).compactMap { index in
            let facts = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any]
            guard let width = facts?[kCGImagePropertyPixelWidth as String] as? Int,
                  let density = facts?[kCGImagePropertyDPIWidth as String] as? Double else { return nil }
            return "\(width)@\(Int(density))"
        }.sorted()
    }

    @Test func holdsEverySizeOfAnIconSetInBothDensities() throws {
        let picture = try TestPicture.image(width: 1024, height: 1024, colour: TestPicture.orange)
        let bytes = try IconFile.bytes(showing: picture)
        #expect(bytes.prefix(4) == Data("icns".utf8))
        #expect(try sizes(in: bytes) == ["1024@144", "128@72", "16@72", "256@144", "256@72", "32@144", "32@72",
                                         "512@144", "512@72", "64@144"])
    }

    @Test func findsTheLargestPictureInAnIconFile() throws {
        let scene = try ProfileScene()
        defer { scene.remove() }
        let file = scene.root.appendingPathComponent("app.icns")
        try scene.write(try IconFile.bytes(showing: TestPicture.image(width: 1024, height: 1024)), to: file)
        #expect(IconFile.largestPicture(in: file)?.width == 1024)
        #expect(IconFile.largestPicture(in: scene.root.appendingPathComponent("missing.icns")) == nil)
    }
}

@Suite struct IconChangeTests {
    let scene: ProfileScene
    let work: ProfileName

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeMaster()
        try scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: scene.locations.logo(of: work))
    }

    private var locations: Locations { scene.locations }
    private var launcher: LauncherApp { LauncherApp(app: locations.launcher(of: work)) }

    private func stopMessage(changingIconTo colour: String? = "#22AA44", label: String? = nil,
                             logo source: String? = nil) throws -> String? {
        do {
            var request = IconRequest(name: work, colour: try colour.map(scene.colour), label: label.flatMap(IconLabel.init))
            if let source, case .found(let logo) = try scene.profiles.findLogo(source) { request.logo = .replace(logo) }
            try scene.profiles.changeIcon(request, launcher: scene.launcherProgram)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func storedPicture() -> PNGPicture? {
        FileManager.default.contents(atPath: locations.icon(of: work).path).flatMap { PNGPicture($0) }
    }

    private func nothingChanged(since before: [String]) -> Bool {
        scene.everyPathButTheLog() == before && scene.text(of: locations.colour(of: work)) == "#3366CC\n"
            && scene.text(of: locations.icon(of: work)) == "icon\n" && scene.text(of: launcher.program) == "launch\n"
            && scene.icons.calls.isEmpty
    }

    @Test func storesThePictureAndTheColourAndGivesTheLauncherItsIconAndProgram() throws {
        defer { scene.remove() }
        #expect(try stopMessage() == nil)
        #expect(storedPicture()?.width == 1024)
        #expect(scene.text(of: locations.colour(of: work)) == "#22AA44\n")
        #expect(try Data(contentsOf: launcher.icon).prefix(4) == Data("icns".utf8))
        #expect(try Data(contentsOf: launcher.program) == ProfileScene.launcherProgramBytes)
        #expect(scene.permissions(of: launcher.program) == 0o755)
        #expect(scene.permissions(of: launcher.icon) == 0o644)
        #expect(launcher.isSigned(accordingTo: scene.verifier))
        #expect(Files.lastChange(of: launcher.app) == scene.now)
        #expect(scene.log.contains("Changing the icon of \"Work\" finished."))
    }

    @Test func aBashMadeLauncherKeepsItsIdentifierAndItsNameAndGetsTheSwiftLauncherProgram() throws {
        defer { scene.remove() }
        let facts = try Data(contentsOf: launcher.facts)
        #expect(scene.text(of: launcher.program) == "launch\n")
        #expect(try stopMessage() == nil)
        #expect(try Data(contentsOf: launcher.facts) == facts)
        #expect(scene.text(of: launcher.nameFile) == "Work")
        #expect(try Data(contentsOf: launcher.program) == ProfileScene.launcherProgramBytes)
    }

    @Test func theIconIsAppliedOnlyToAFreshCopyThatThenTakesThePlaceOfTheOldOne() throws {
        defer { scene.remove() }
        let copy = locations.appCopy(of: work)
        #expect(try stopMessage() == nil)
        let call = try #require(scene.icons.calls.first)
        #expect(scene.icons.calls.count == 1)
        #expect(call.picture == locations.icon(of: work))
        #expect(call.target == locations.incomingCopy(of: work, madeByProcess: ProcessInfo.processInfo.processIdentifier))
        #expect(call.target != copy)
        #expect(call.targetTopFolder == ["Contents"])
        #expect(Version.ofApp(at: copy)?.description == ProfileScene.masterVersion)
        #expect(scene.names(in: copy) == ["Contents", "Icon\r"])
        #expect(scene.names(in: locations.appCopies) == ["Brave Work.app"])
        #expect(scene.names(in: locations.retiredCopies).isEmpty)
    }

    @Test func theProfileDataIsNotTouched() throws {
        defer { scene.remove() }
        #expect(try stopMessage() == nil)
        #expect(scene.text(of: scene.bookmarks(of: work)) == "bookmarks of Work\n")
        #expect(scene.names(in: locations.data(of: work)) == ["Default"])
    }

    @Test func refusesWhileTheProfileIsRunning() throws {
        defer { scene.remove() }
        scene.apps.running = [locations.appCopy(of: work)]
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "quit Brave Work first, so its app copy can be replaced.")
        #expect(nothingChanged(since: before))
        #expect(scene.log.contains("Changing the icon of \"Work\" failed: quit Brave Work first"))
    }

    @Test func refusesWhileAnotherProcessRunsFromTheAppCopy() throws {
        defer { scene.remove() }
        scene.apps.inUseByOtherProcesses = [locations.appCopy(of: work)]
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "quit Brave Work first, so its app copy can be replaced.")
        #expect(nothingChanged(since: before))
    }

    @Test func refusesAProfileWithoutAnAppCopy() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: locations.appCopy(of: work))
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "no Brave copy for \"Work\". Add the profile first.")
        #expect(nothingChanged(since: before))
    }

    @Test func leavesALauncherAloneThatTheInstallerDidNotMake() throws {
        defer { scene.remove() }
        try scene.write("Other", to: launcher.nameFile)
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "\"\(launcher.app.path)\" is not a launcher made by the installer. It is left alone.")
        #expect(scene.everyPathButTheLog() == before && scene.text(of: launcher.program) == "launch\n")
    }

    @Test func refusesWhenNoBravePassesItsSignatureCheck() throws {
        defer { scene.remove() }
        try scene.makeMaster(team: "EVILTEAM99")
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage()?.hasPrefix("no Brave app passed its signature check.") == true)
        #expect(nothingChanged(since: before))
    }

    @Test func refusesWhenTheLauncherProgramIsMissing() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: scene.launcherProgram)
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "the Launcher program was not found at \(scene.launcherProgram.path).")
        #expect(nothingChanged(since: before))
    }

    @Test func refusesToRunAsRootAndWritesNoLog() throws {
        defer { scene.remove() }
        scene.userID = 0
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "this must not run as root.")
        #expect(nothingChanged(since: before) && !scene.exists(locations.launcherLog))
    }

    @Test func withoutAColourTheStoredOneIsUsedAgain() throws {
        defer { scene.remove() }
        #expect(try stopMessage(changingIconTo: nil, label: "Lab") == nil)
        #expect(scene.text(of: locations.colour(of: work)) == "#3366CC\n")
        #expect(storedPicture()?.width == 1024)
    }

    @Test func withoutAColourAndWithoutAStoredOneItStops() throws {
        defer { scene.remove() }
        try FileManager.default.removeItem(at: locations.colour(of: work))
        #expect(try stopMessage(changingIconTo: nil) == "no colour is stored for \"Work\" yet, so one must be given.")
        #expect(scene.text(of: locations.icon(of: work)) == "icon\n")
    }

    @Test func aStoredLogoIsDrawnAndSaidSo() throws {
        defer { scene.remove() }
        try scene.write(try TestPicture.png(width: 300, height: 300), to: locations.logo(of: work))
        #expect(try stopMessage() == nil)
        #expect(scene.shown.contains("Adding the logo from \(locations.logo(of: work).path). The label is left out."))
    }

    @Test func aStoredLogoThatIsNoPNGStopsTheRunBeforeAnythingChanges() throws {
        defer { scene.remove() }
        try scene.write("logo\n", to: locations.logo(of: work))
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "cannot read the logo picture \(locations.logo(of: work).path).")
        #expect(nothingChanged(since: before))
    }

    @Test func aLinkWhereTheStoredLogoBelongsIsNotReadThrough() throws {
        defer { scene.remove() }
        let elsewhere = scene.outside.appendingPathComponent("logo.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: elsewhere)
        try FileManager.default.createDirectory(at: locations.logos, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: locations.logo(of: work), withDestinationURL: elsewhere)
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage() == "\(locations.logo(of: work).path) is not a plain file. Nothing was changed.")
        #expect(nothingChanged(since: before))
    }

    @Test func aNewLogoFromAFileIsStoredAndDrawn() throws {
        defer { scene.remove() }
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        #expect(try stopMessage(logo: mine.path) == nil)
        #expect(FileManager.default.contents(atPath: locations.logo(of: work).path).flatMap { PNGPicture($0) }?.width == 300)
        #expect(scene.permissions(of: locations.logo(of: work)) == 0o600)
        #expect(scene.shown.contains("Stored the logo at \(locations.logo(of: work).path)"))
    }

    @Test func aNewLogoThatCannotBeDrawnIsNotStored() throws {
        defer { scene.remove() }
        let white = scene.root.appendingPathComponent("net/white.png")
        try scene.write(try TestPicture.png(width: 200, height: 200, colour: TestPicture.white), to: white)
        let before = scene.everyPathButTheLog()
        #expect(try stopMessage(logo: white.path) == "the logo picture is empty.")
        #expect(nothingChanged(since: before))
    }

    @Test func aNewLogoReplacesTheOneThatIsStored() throws {
        defer { scene.remove() }
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        try scene.write("logo\n", to: locations.logo(of: work))
        #expect(try stopMessage(logo: mine.path) == nil)
        #expect(PNGPicture(try Data(contentsOf: locations.logo(of: work)))?.width == 300)
        #expect(try scene.profiles.list().first?.hasLogo == true)
    }

    @Test func aStoredLogoCanBeRemovedAndTheLabelShowsAgain() throws {
        defer { scene.remove() }
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        #expect(try stopMessage(logo: mine.path) == nil)
        let withLogo = try Data(contentsOf: locations.icon(of: work))
        try scene.profiles.changeIcon(IconRequest(name: work, logo: .remove), launcher: scene.launcherProgram)
        #expect(!scene.exists(locations.logo(of: work)))
        #expect(try Data(contentsOf: locations.icon(of: work)) != withLogo)
        #expect(try scene.profiles.list().first?.hasLogo == false)
        try scene.profiles.changeIcon(IconRequest(name: work, logo: .remove), launcher: scene.launcherProgram)
    }

    @Test func changingOnlyTheColourKeepsTheLabelAndTheLogo() throws {
        defer { scene.remove() }
        let lab = try #require(IconLabel("Lab"))
        try scene.profiles.changeIcon(IconRequest(name: work, colour: try scene.colour("#22AA44"), label: lab),
                                      launcher: scene.launcherProgram)
        #expect(scene.text(of: locations.label(of: work)) == "Lab\n")
        let labelled = try Data(contentsOf: locations.icon(of: work))
        try scene.profiles.changeIcon(IconRequest(name: work, colour: try scene.colour("#AA2244")),
                                      launcher: scene.launcherProgram)
        let summary = try #require(try scene.profiles.list().first)
        #expect(summary.label == lab && summary.colour?.text == "#AA2244" && summary.icon == locations.icon(of: work))
        try scene.profiles.changeIcon(IconRequest(name: work, colour: try scene.colour("#22AA44")),
                                      launcher: scene.launcherProgram)
        #expect(try Data(contentsOf: locations.icon(of: work)) == labelled)
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        #expect(try stopMessage(logo: mine.path) == nil)
        let logo = try Data(contentsOf: locations.logo(of: work))
        #expect(try stopMessage(changingIconTo: "#AA2244") == nil)
        #expect(try Data(contentsOf: locations.logo(of: work)) == logo && scene.text(of: locations.label(of: work)) == "Lab\n")
    }

    @Test func stopsWhenTheAppCopyCannotBeReplaced() throws {
        defer { scene.remove() }
        scene.verifier = TeamFileVerifier(rejectsFreshCopies: true)
        #expect(try stopMessage()?.hasPrefix("the app copy of \"Work\" could not be replaced.") == true)
        #expect(Version.ofApp(at: locations.appCopy(of: work))?.description == "158.1.100.59")
    }
}
