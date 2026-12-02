import Foundation
import Testing
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct AddCommandTests {
    let terminal: CommandLineScene
    let work: ProfileName
    let site = StubbedSite()

    init() throws {
        terminal = try CommandLineScene()
        work = try terminal.scene.name("Work")
        try terminal.scene.makeMaster()
    }

    private var scene: ProfileScene { terminal.scene }
    private var locations: Locations { terminal.locations }
    private var workLogo: URL { locations.logo(of: work) }

    private func add(_ arguments: String..., typing answers: [String] = []) -> Int32 {
        terminal.run(["profile", "add"] + arguments, typing: answers)
    }

    private func addWorkWithLogo(from address: String) -> Int32 {
        scene.sites = site.fetcher
        return add("Work", "--colour", "#3366CC", "--logo", address, "--yes")
    }

    private func isSetUp(_ profile: ProfileName) -> Bool {
        Files.isFolderNotLink(locations.launcher(of: profile)) && Files.isFolderNotLink(locations.appCopy(of: profile))
            && Files.isFolderNotLink(locations.data(of: profile))
    }

    private var nothingWasSetUp: Bool {
        scene.names(in: locations.launchers).isEmpty && scene.names(in: locations.appCopies).isEmpty
            && scene.names(in: locations.profileData).isEmpty && !scene.exists(locations.logos)
            && !scene.exists(locations.icons) && scene.apps.broughtToFront.isEmpty
    }

    private func storedLogoSide() -> Int? {
        FileManager.default.contents(atPath: workLogo.path).flatMap { PNGPicture($0) }?.width
    }

    private func askedOnlyTheSite() -> Bool {
        site.asked.allSatisfy { $0.hasPrefix(site.home + "/") || $0.hasPrefix(site.withWWW + "/") }
    }

    private func serveGoodSite() throws {
        let page = """
            <!doctype html>
            <html><head><title>Example</title>
            <link rel="icon" href="/favicon.ico">
            <link rel="icon" type="image/png" sizes="32x32" href="/small.png">
            <LINK REL="Apple-Touch-Icon" href="/touch.png">
            <link rel="icon" sizes="192x192" href="img/icon192.png">
            <link rel="manifest" href="/site.webmanifest">
            </head><body><p>unclosed
            """
        let manifest = """
            {"name":"Example","icons":[{"src":"icons/icon512.png","sizes":"512x512","type":"image/png"},\
            {"src":"/small.png","sizes":"32x32"}]}
            """
        site.serve(site.home + "/", .moved(to: site.withWWW + "/start/"))
        site.serve(site.withWWW + "/start/", .page(page))
        site.serve(site.withWWW + "/site.webmanifest", .page(manifest))
        try site.servePicture(site.withWWW + "/touch.png", side: 180)
        try site.servePicture(site.withWWW + "/start/img/icon192.png", side: 192)
        try site.servePicture(site.withWWW + "/icons/icon512.png", side: 512)
        try site.servePicture(site.withWWW + "/small.png", side: 32)
    }

    @Test func optionsOnlyAndNoLogo() throws {
        defer { terminal.remove() }
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 0)
        #expect(isSetUp(work))
        #expect(scene.text(of: locations.colour(of: work)) == "#3366CC\n")
        #expect(terminal.printed("  Label: Work"))
        #expect(scene.apps.broughtToFront == [locations.launcher(of: work)])
        #expect(terminal.printed("Join your sync chain there with your sync code."))
        #expect(scene.unreachableSites.asked.isEmpty)
        #expect(!scene.exists(locations.logos))
    }

    @Test func aLongNameGetsALabelThatFits() throws {
        defer { terminal.remove() }
        #expect(add("Client A and a long tail", "--colour=#3366CC", "--yes") == 0)
        #expect(terminal.printed("  Label: Client A and"))
    }

    @Test func theProfileAlreadyExists() throws {
        defer { terminal.remove() }
        try FileManager.default.createDirectory(at: locations.data(of: work), withIntermediateDirectories: true)
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "the data folder of \"Work\" still exists: \(locations.data(of: work).path). "
            + "Add --use-existing-data to set the profile up around it, or choose another name. Nothing was changed."))
        #expect(scene.names(in: locations.launchers).isEmpty && scene.names(in: locations.appCopies).isEmpty)
        #expect(scene.names(in: locations.data(of: work)).isEmpty && scene.apps.broughtToFront.isEmpty)
    }

    @Test func badValuesAndMissingValues() throws {
        defer { terminal.remove() }
        #expect(add("../Work", "--colour", "#3366CC", "--yes") == 2)
        #expect(add("Work", "--colour", "blue", "--yes") == 2)
        #expect(add("Work", "--colour", "#3366CC", "--label", "Far too long a label", "--yes") == 2)
        #expect(add("Work", "--colour", "#3366CC", "--logo", "http://example.com", "--yes") == 1)
        #expect(add("Work", "--colour", "#3366CC", "--logo", "/no/such/file.png", "--yes") == 1)
        #expect(add("Work", "--colour", "#3366CC") == 1)
        #expect(add("Work", "--yes") == 1)
        #expect(add("--colour", "#3366CC", "--yes") == 1)
        #expect(nothingWasSetUp)
        #expect(scene.unreachableSites.asked.isEmpty)
    }

    @Test func logoFromAWebsite() throws {
        defer { terminal.remove() }
        try serveGoodSite()
        #expect(addWorkWithLogo(from: site.root) == 0)
        #expect(storedLogoSide() == 512)
        #expect(terminal.printed("Adding the logo from \(workLogo.path). The label is left out."))
        #expect(terminal.printed("  Logo: 512 x 512 pixels, fetched from \(site.withWWW)/icons/icon512.png"))
        #expect(terminal.printed("A company's logo belongs to that company. Check that you may use it."))
        #expect(askedOnlyTheSite())
        #expect(!site.asked.contains { $0.contains("small.png") })
        #expect(!site.asked.contains { $0.contains("favicon.ico") })
        #expect(site.asked.allSatisfy { $0.hasPrefix("https://") })
    }

    @Test func linksThatLeaveTheSiteAndTextThatTriesToRun() throws {
        defer { terminal.remove() }
        let other = site.otherSite
        let otherHost = other.dropFirst("https://".count)
        let page = """
            <html><head>
            <link rel="apple-touch-icon" sizes="512x512" href="https://cdn.\(otherHost)/big.png">
            <link rel="apple-touch-icon" sizes="400x400" href="//\(otherHost)/big.png">
            <link rel="apple-touch-icon" sizes="300x300" href="http://\(site.root)/plain.png">
            <link rel="apple-touch-icon" sizes="300x300" href="data:image/png;base64,AAAA">
            <link rel="apple-touch-icon" sizes="300x300" href="file:///etc/hosts">
            <link rel="apple-touch-icon" sizes="*" href="/$(touch pwned-one).png">
            <link rel="apple-touch-icon" sizes="250x250" href="/`touch pwned-two`.png">
            <link rel="apple-touch-icon" sizes="240x240" href="/a.png; touch pwned-three">
            <link rel="apple-touch-icon" sizes="230x230" href="-o /tmp/pwned-four">
            <link rel="apple-touch-icon" sizes="220x220" href="https://\(site.root).\(otherHost)/big.png">
            <link rel="apple-touch-icon" sizes="180x180" href="/touch.png">
            <link rel="manifest" href="\(other)/site.webmanifest">
            </head></html>
            """
        site.serve(site.home + "/", .page(page))
        try site.servePicture(site.home + "/touch.png", side: 180)
        try site.servePicture("https://cdn.\(otherHost)/big.png", side: 512)
        try site.servePicture(other + "/big.png", side: 512)
        try site.servePicture("https://\(site.root).\(otherHost)/big.png", side: 512)
        #expect(addWorkWithLogo(from: site.home + "/") == 0)
        #expect(storedLogoSide() == 180)
        #expect(askedOnlyTheSite())
        #expect(!scene.everyPathButTheLog().contains { $0.contains("pwned") })
        #expect(site.asked.allSatisfy { SiteAddress($0) != nil })
    }

    @Test func aSiteThatOnlySendsUsElsewhereStopsTheRunAndNothingIsSetUp() throws {
        defer { terminal.remove() }
        site.serve(site.home + "/", .moved(to: site.otherSite + "/landing"))
        site.serve(site.otherSite + "/landing", .page("<link rel=\"apple-touch-icon\" href=\"/touch.png\">"))
        try site.servePicture(site.otherSite + "/touch.png", side: 512)
        site.serve(site.home + "/apple-touch-icon.png", .moved(to: site.otherSite + "/apple-touch-icon.png"))
        try site.servePicture(site.otherSite + "/apple-touch-icon.png", side: 512)
        #expect(addWorkWithLogo(from: site.root) == 1)
        #expect(terminal.stopped(because: "the logo \"\(site.root)\" cannot be used: "
            + "\(site.root) gave no answer that could be read."))
        #expect(askedOnlyTheSite())
        #expect(nothingWasSetUp)
    }

    @Test func aSiteWithoutASquarePNGOf128PixelsOrMoreGivesTheLabelInstead() throws {
        defer { terminal.remove() }
        let page = """
            <html><head>
            <link rel="apple-touch-icon" sizes="900x900" href="/huge.png">
            <link rel="apple-touch-icon" sizes="800x800" href="/wide.png">
            <link rel="apple-touch-icon" sizes="700x700" href="/photo.png">
            <link rel="apple-touch-icon" sizes="600x600" href="/tiny.png">
            <link rel="apple-touch-icon" sizes="500x500" href="/text.png">
            </head></html>
            """
        site.serve(site.home + "/", .page(page))
        site.serve(site.home + "/huge.png", .body(try TestPicture.png(width: 256, height: 256) + Data(count: 4_194_304)))
        site.serve(site.home + "/wide.png", .body(try TestPicture.png(width: 400, height: 200)))
        site.serve(site.home + "/photo.png", .body(try TestPicture.bmp(width: 300, height: 300)))
        site.serve(site.home + "/tiny.png", .body(try TestPicture.png(width: 64, height: 64)))
        site.serve(site.home + "/text.png", .page("<html>not a picture</html>"))
        #expect(addWorkWithLogo(from: site.root) == 0)
        #expect(site.asked.count == 7)
        #expect(terminal.printed("No logo: no square PNG icon of at least 128 pixels was found on \(site.root). "
            + "The label is used instead."))
        #expect(!scene.exists(locations.logos))
        #expect(isSetUp(work) && terminal.printed("  Label: Work"))
    }

    @Test func logoFromAPNGFile() throws {
        defer { terminal.remove() }
        let photo = scene.root.appendingPathComponent("net/photo.jpg")
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.bmp(width: 300, height: 300), to: photo)
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        #expect(add("Work", "--colour", "#3366CC", "--logo", photo.path, "--yes") == 1)
        #expect(nothingWasSetUp)
        #expect(add("Work", "--colour", "#3366CC", "--logo", mine.path, "--yes") == 0)
        #expect(storedLogoSide() == 300)
        #expect(scene.unreachableSites.asked.isEmpty)
    }

    @Test func aLogoIsAlreadyThere() throws {
        defer { terminal.remove() }
        let mine = scene.root.appendingPathComponent("net/mine.png")
        try scene.write(try TestPicture.png(width: 300, height: 300), to: mine)
        try scene.write(try TestPicture.png(width: 200, height: 200), to: workLogo)
        let oldLogo = try Data(contentsOf: workLogo)
        #expect(add("Work", "--colour", "#3366CC", "--logo", mine.path, "--yes") == 1)
        #expect(terminal.stopped(because: "a logo for \"Work\" already exists: \(workLogo.path). "
            + "Delete it, or leave out --logo."))
        #expect(try Data(contentsOf: workLogo) == oldLogo)
        #expect(!isSetUp(work) && scene.names(in: locations.launchers).isEmpty)
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 0)
        #expect(try Data(contentsOf: workLogo) == oldLogo)
    }

    @Test func aLinkWhereTheStoredLogoBelongsStopsTheRun() throws {
        defer { terminal.remove() }
        let elsewhere = scene.outside.appendingPathComponent("logo.png")
        try scene.write(try TestPicture.png(width: 200, height: 200), to: elsewhere)
        try FileManager.default.createDirectory(at: locations.logos, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: workLogo, withDestinationURL: elsewhere)
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "\(workLogo.path) is not a plain file. Nothing was changed."))
        #expect(scene.names(in: locations.launchers).isEmpty && scene.names(in: locations.profileData).isEmpty)
    }

    @Test func questionsAllAnsweredWithEnterWhereThatIsAllowed() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        #expect(add(typing: ["Work", "", "#112233", "", "", "yes"]) == 0)
        #expect(terminal.count(ofLinesHolding: "No valid colour yet.") == 1)
        #expect(scene.text(of: locations.colour(of: work)) == "#112233\n" && terminal.printed("  Label: Work"))
        #expect(scene.apps.broughtToFront == [locations.launcher(of: work)])
    }

    @Test func questionsWithWrongAnswersFirst() throws {
        defer { terminal.remove() }
        let clientA = try scene.name("Client A")
        terminal.isAtTerminal = true
        #expect(add(typing: ["bad/name", "Client A", "", "blue", "3366cc", "/no/such/file.png", "",
                             "Far too long a label", "Lab", "yes"]) == 0)
        #expect(terminal.printed("The name may only hold letters, digits, spaces and dashes, 31 characters at most."))
        #expect(terminal.count(ofLinesHolding: "No valid colour yet.") == 2)
        #expect(terminal.printed("That cannot be used: there is no such file."))
        #expect(terminal.printed("The label may only hold letters, digits, spaces and dashes, 12 characters at most."))
        #expect(scene.text(of: locations.colour(of: clientA)) == "#3366cc\n" && terminal.printed("  Label: Lab"))
    }

    @Test func questionsThenNoAtTheEnd() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        #expect(add(typing: ["Work", "#3366CC", "", "", "no"]) == 1)
        #expect(terminal.printed("This will be set up:"))
        #expect(nothingWasSetUp)
    }

    @Test func theQuestionsGoToStandardErrorAndTheAnswersAreNotEchoedToStandardOutput() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        #expect(add(typing: ["Work", "#3366CC", "", "", "yes"]) == 0)
        #expect(terminal.standardError.contains("Profile name, for example Work: Colour, for example #3366CC: "))
        #expect(terminal.standardError.contains("Type yes to set it up, or anything else to stop: "))
        #expect(!terminal.standardOutput.contains("Profile name, for example") && !terminal.standardOutput.contains("Type yes"))
    }

    @Test func theInstallerFails() throws {
        defer { terminal.remove() }
        scene.verifier = TeamFileVerifier(rejectsFreshCopies: true)
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "the copy of Brave failed its signature check. Nothing was set up."))
        #expect(!scene.exists(locations.icons))
        #expect(scene.apps.broughtToFront.isEmpty)
    }

    @Test func noAnswerAtAQuestionStopsTheRun() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        #expect(add(typing: ["Work"]) == 1)
        #expect(terminal.stopped(because: "there was no answer. Nothing was changed."))
        #expect(nothingWasSetUp)
    }

    @Test func refusesToRunAsRoot() throws {
        defer { terminal.remove() }
        scene.userID = 0
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "this must not run as root."))
        #expect(nothingWasSetUp && !scene.exists(locations.launcherLog))
    }

    @Test func theProfileIsStillSetUpWhenItsIconCannotBeMade() throws {
        defer { terminal.remove() }
        try scene.write("not a picture", to: locations.masterApp.appendingPathComponent("Contents/Resources/app.icns"))
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 0)
        #expect(isSetUp(work))
        #expect(terminal.printed("The profile is set up, but its icon could not be made. It has Brave's own icon."))
        #expect(terminal.printed("Try again later with: psplit profile icon \"Work\" --colour \"#3366CC\" --label \"Work\""))
        #expect(terminal.standardError.contains("The icon could not be made: cannot read "))
        #expect(scene.apps.broughtToFront == [locations.launcher(of: work)])
    }

    @Test func saysSoWhenTheProfileCannotBeOpened() throws {
        defer { terminal.remove() }
        scene.apps.refusesToOpen = true
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 0)
        #expect(terminal.printed("The profile could not be opened from here. Open it yourself: \(locations.launcher(of: work).path)"))
    }

    @Test func browserChromeSetsUpAChromeProfileFromTheChromeInApplications() throws {
        defer { terminal.remove() }
        #expect(add("Work", "--browser", "chrome", "--colour", "#3366CC", "--yes") == 1)
        #expect(terminal.stopped(because: "Chrome cannot be used. Install Google Chrome in /Applications first. Nothing was changed."))
        #expect(nothingWasSetUp)
        try scene.makeInstalledChrome()
        #expect(add("Work", "--browser", "chrome", "--colour", "#3366CC", "--yes") == 0)
        #expect(terminal.printed("  Browser: Chrome"))
        #expect(terminal.printed("  App to start it: \(locations.launcher(of: work, browser: .chrome).path)"))
        #expect(terminal.printed("Chrome Work is set up.") && !terminal.printed("Join your sync chain there with your sync code."))
        #expect(scene.names(in: locations.appCopies) == ["Chrome Work.app"])
        #expect(terminal.run("profile", "list") == 0)
        #expect(terminal.printed("Work  Chrome \(ProfileScene.chromeVersion)"))
    }

    @Test func atATerminalItAsksForTheBrowserOnlyWhenChromeCanBeUsed() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        try scene.makeInstalledChrome()
        #expect(add("Work", "--colour", "#3366CC", typing: ["firefox", "chrome", "", "", "yes"]) == 0)
        #expect(terminal.printed("Type brave or chrome."))
        #expect(scene.names(in: locations.appCopies) == ["Chrome Work.app"])
    }

    @Test func withYesAtATerminalItAsksNoOptionalQuestion() throws {
        defer { terminal.remove() }
        terminal.isAtTerminal = true
        #expect(add("Work", "--colour", "#3366CC", "--yes") == 0)
        #expect(terminal.standardError.isEmpty)
    }
}

@Suite struct IconCommandTests {
    let terminal: CommandLineScene
    let work: ProfileName

    init() throws {
        terminal = try CommandLineScene()
        work = try terminal.scene.name("Work")
        try terminal.scene.makeMaster()
        try terminal.scene.makeProfileAsTheBashInstallerDid("Work")
        try FileManager.default.removeItem(at: terminal.locations.logo(of: work))
    }

    @Test func changesTheIconAndSaysDone() {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "icon", "Work", "--colour=#22AA44", "--label", "Lab") == 0)
        #expect(terminal.scene.text(of: terminal.locations.colour(of: work)) == "#22AA44\n")
        #expect(terminal.lines.suffix(2) == ["Done. Open Brave Work to see the new icon.", ""])
    }

    @Test func aLogoThatCannotBeUsedStopsTheRunWithAFailingExit() {
        defer { terminal.remove() }
        #expect(terminal.run("profile", "icon", "Work", "--logo", "/no/such/file.png") == 1)
        #expect(terminal.stopped(because: "the logo \"/no/such/file.png\" cannot be used: there is no such file."))
        #expect(terminal.run("profile", "icon", "Work", "--logo", "https://exa mple.com/") == 1)
        #expect(terminal.stopped(because: "the logo \"https://exa mple.com/\" cannot be used: that is not a plain https address."))
        #expect(terminal.run("profile", "icon", "Work", "--logo", "example.com") == 1)
        #expect(terminal.stopped(because: "the logo \"example.com\" cannot be used: example.com gave no answer that could be read."))
        #expect(terminal.scene.text(of: terminal.locations.icon(of: work)) == "icon\n")
        #expect(!terminal.scene.exists(terminal.locations.logo(of: work)))
    }

    @Test func aRunningProfileStopsTheRun() {
        defer { terminal.remove() }
        terminal.scene.apps.running = [terminal.locations.appCopy(of: work)]
        #expect(terminal.run("profile", "icon", "Work") == 1)
        #expect(terminal.stopped(because: "quit Brave Work first, so its app copy can be replaced."))
    }
}
