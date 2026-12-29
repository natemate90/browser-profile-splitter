import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct SiteAddressTests {
    private func site(_ text: String) throws -> Site {
        let address = try #require(SiteAddress(text))
        return try #require(Site(startingAt: address))
    }

    @Test(arguments: ["https://example.com", "https://example.com/", "https://www.example.com:8443/a/b.png?x=1&y=2",
                      "https://example.com/a%20b/~c,d:e@f!g+h"])
    func acceptsPlainHTTPSAddresses(_ text: String) {
        #expect(SiteAddress(text)?.text == text)
    }

    @Test(arguments: ["http://example.com/", "https://", "https://example.com/a b", "https://example.com/$(touch x).png",
                      "https://example.com/`x`.png", "https://example.com/a.png; touch x", "https://user@example.com/",
                      "https://example.com/a\"b", "https://example.com/a#b", "ftp://example.com/", "example.com",
                      "https://example.com:123456/", "https://exa_mple.com/", " https://example.com/", "https://example.com/\n"])
    func refusesEverythingElse(_ text: String) {
        #expect(SiteAddress(text) == nil)
    }

    @Test func splitsAnAddressIntoItsParts() throws {
        let address = try #require(SiteAddress("https://www.example.com:8443/start/page.html?x=/y"))
        #expect(address.host == "www.example.com")
        #expect(address.port == ":8443")
        #expect(address.origin == "https://www.example.com:8443")
        #expect(address.path == "/start/page.html?x=/y")
    }

    @Test func theSiteIsTheNamedHostWithoutWWWInLowerCase() throws {
        #expect(try site("https://WWW.Example.com/").root == "example.com")
        #expect(try site("https://shop.example.com/").root == "shop.example.com")
    }

    @Test(arguments: ["https://localhost/", "https://example/", "https://-example.com/", "https://example..com/",
                      "https://www.com./"])
    func aHostThatIsNoPlainNameWithADotIsNoSite(_ text: String) {
        #expect(SiteAddress(text).flatMap(Site.init(startingAt:)) == nil)
    }

    @Test(arguments: [("https://example.com/a", true), ("https://www.example.com/a", true), ("https://cdn.img.example.com/a", true),
                      ("https://EXAMPLE.com/a", true), ("https://example.com:8443/a", true),
                      ("https://other.example/a", false), ("https://example.com.other.example/a", false),
                      ("https://notexample.com/a", false), ("https://example.co/a", false)])
    func holdsTheSiteItselfAndItsSubdomainsOnly(_ text: String, _ isHeld: Bool) throws {
        let address = try #require(SiteAddress(text))
        #expect(try site("https://example.com/").holds(address) == isHeld)
        #expect(try site("https://example.com/").holds(try #require(URL(string: text))) == isHeld)
    }

    @Test func aRedirectTargetThatIsNoPlainHTTPSAddressIsNotInTheSite() throws {
        let example = try site("https://example.com/")
        #expect(!example.holds(try #require(URL(string: "http://example.com/a"))))
        #expect(!example.holds(try #require(URL(string: "https://user:secret@example.com/a"))))
        #expect(!example.holds(try #require(URL(string: "file:///etc/hosts"))))
    }

    @Test(arguments: [("/touch.png", "https://www.example.com/touch.png"),
                      ("img/icon.png", "https://www.example.com/start/img/icon.png"),
                      ("./img/icon.png", "https://www.example.com/start/img/icon.png"),
                      ("../icon.png", "https://www.example.com/icon.png"),
                      ("?v=2", "https://www.example.com/start/index.html?v=2"),
                      ("icon.png?v=2", "https://www.example.com/start/icon.png?v=2"),
                      ("https://cdn.example.com/i.png", "https://cdn.example.com/i.png"),
                      ("//cdn.example.com/i.png", "https://cdn.example.com/i.png"),
                      (" /to\tuch.png\n", "https://www.example.com/touch.png"),
                      ("/touch.png#top", "https://www.example.com/touch.png"),
                      ("-o /tmp/x", "https://www.example.com/start/-o/tmp/x")])
    func resolvesALinkAgainstThePageItWasFoundOn(_ link: String, _ expected: String) throws {
        let page = try #require(SiteAddress("https://www.example.com/start/index.html?lang=en"))
        #expect(try site("https://example.com/").address(of: link, foundAt: page)?.text == expected)
    }

    @Test func twoSpellingsOfOneFileGiveOneAddress() throws {
        let page = try #require(SiteAddress("https://example.com/start/"))
        let example = try site("https://example.com/")
        #expect(example.address(of: "./x.png", foundAt: page) == example.address(of: "x.png", foundAt: page))
        #expect(example.address(of: "a/../x.png", foundAt: page) == example.address(of: "x.png", foundAt: page))
    }

    @Test(arguments: ["", "#top", "https://other.example/i.png", "//other.example/i.png", "http://example.com/i.png",
                      "data:image/png;base64,AAAA", "file:///etc/hosts", "javascript:alert(1)", "/$(touch x).png",
                      "/a.png; touch x", "//other.example", "https://example.com@other.example/i.png"])
    func refusesALinkThatLeavesTheSiteOrIsNoPlainAddress(_ link: String) throws {
        let page = try #require(SiteAddress("https://www.example.com/start/"))
        #expect(try site("https://example.com/").address(of: link, foundAt: page) == nil)
    }

    @Test func whateverALinkHoldsTheResultIsAPlainAddressInsideTheSiteOrNothing() throws {
        let page = try #require(SiteAddress("https://www.example.com/start/"))
        let example = try site("https://example.com/")
        for link in ["/`touch x`.png", "/a b.png", "/<x>.png", "/é.png", "\\\\other.example\\x.png", "/%zz.png", "x y z"] {
            let found = example.address(of: link, foundAt: page)
            #expect(found.map { example.holds($0) && SiteAddress($0.text) != nil } ?? true)
        }
    }
}

@Suite struct LinkTagsTests {
    @Test func readsTagsInAnyCaseWithAnyQuotingAndWithoutClosing() {
        let tags = LinkTags.attributes(ofEachTagIn: """
            <html><LINK REL="Apple-Touch-Icon" HREF='/a.png'><link rel=icon sizes=192x192 href=/b.png>
            <link
              rel = "icon"
              href = "/c.png?x=1&amp;y=2" /><linkage rel="icon" href="/no.png"><link rel="icon" href="/cut
            """)
        #expect(tags.count == 4)
        #expect(tags[0] == ["rel": "Apple-Touch-Icon", "href": "/a.png"])
        #expect(tags[1] == ["rel": "icon", "sizes": "192x192", "href": "/b.png"])
        #expect(tags[2] == ["rel": "icon", "href": "/c.png?x=1&y=2"])
        #expect(tags[3]["href"] == "/cut")
    }

    @Test func survivesBrokenMarkup() {
        #expect(LinkTags.attributes(ofEachTagIn: "").isEmpty)
        #expect(LinkTags.attributes(ofEachTagIn: "<link").isEmpty)
        #expect(LinkTags.attributes(ofEachTagIn: "<link ") == [[:]])
        #expect(LinkTags.attributes(ofEachTagIn: "<link = = / rel") == [["rel": ""]])
        #expect(LinkTags.attributes(ofEachTagIn: "<link rel='icon") == [["rel": "icon"]])
        #expect(LinkTags.attributes(ofEachTagIn: "<link rel=a rel=b>") == [["rel": "a"]])
        #expect(LinkTags.attributes(ofEachTagIn: String(repeating: "<link>", count: 1_000)).count == 1_000)
    }

    @Test func aPageOfFiveMegabytesMadeToBeSlowIsStillReadInOnePass() {
        let started = Date()
        #expect(LinkTags.attributes(ofEachTagIn: String(repeating: "<link", count: 1_000_000)).isEmpty)
        #expect(LinkTags.attributes(ofEachTagIn: String(repeating: "<LINK>", count: 800_000)).count == 800_000)
        #expect(LinkTags.attributes(ofEachTagIn: String(repeating: "<link a=", count: 600_000)).count == 1)
        #expect(Date().timeIntervalSince(started) < 30)
    }
}

@Suite struct PageIconsTests {
    let site: Site
    let page: SiteAddress
    let icons: PageIcons

    init() throws {
        page = try #require(SiteAddress("https://example.com/start/"))
        site = try #require(Site(startingAt: page))
        icons = PageIcons(site: site)
    }

    private func candidates(_ html: String) -> [String] {
        icons.candidates(inPage: html, at: page).map { "\($0.declaredSide) \($0.address.path)" }
    }

    @Test func aTouchIconCountsAs180PixelsWhenItNamesNoSize() {
        #expect(candidates("<link rel=\"apple-touch-icon\" href=\"/a.png\">") == ["180 /a.png"])
        #expect(candidates("<link rel=\"apple-touch-icon-precomposed\" sizes=\"152x152\" href=\"/a.png\">") == ["152 /a.png"])
    }

    @Test func aPlainIconNeedsADeclaredSizeOfAtLeast128Pixels() {
        #expect(candidates("<link rel=\"icon\" href=\"/favicon.ico\">").isEmpty)
        #expect(candidates("<link rel=\"icon\" sizes=\"32x32\" href=\"/a.png\">").isEmpty)
        #expect(candidates("<link rel=\"shortcut icon\" sizes=\"128x128\" href=\"/a.png\">") == ["128 /a.png"])
        #expect(candidates("<link rel=\"mask-icon\" sizes=\"512x512\" href=\"/a.svg\">").isEmpty)
        #expect(candidates("<link rel=\"stylesheet\" sizes=\"512x512\" href=\"/a.css\">").isEmpty)
    }

    @Test func linksWithoutAnAddressOrOutsideTheSiteAreLeftOut() {
        #expect(candidates("<link rel=\"apple-touch-icon\">").isEmpty)
        #expect(candidates("<link rel=\"apple-touch-icon\" href=\"https://other.example/a.png\">").isEmpty)
    }

    @Test func readsAtMost40IconLinks() {
        let links = (1...60).map { "<link rel=\"apple-touch-icon\" href=\"/\($0).png\">" }.joined()
        #expect(candidates(links).count == 40)
    }

    @Test(arguments: [("192x192", 192), ("16x16 512X512 32x32", 512), ("any", 0), ("", 0), ("100x200", 0),
                      ("12345x12345", 0), ("064x64", 0), ("x", 0), ("192x192x192", 0)])
    func theDeclaredSizeIsTheLargestSquareOne(_ sizes: String, _ side: Int) {
        #expect(PageIcons.declaredSide(sizes) == side)
    }

    @Test func findsTheFirstManifestLinkInsideTheSite() {
        let html = "<link rel=\"Manifest\" href=\"/site.webmanifest\"><link rel=\"manifest\" href=\"/second.json\">"
        #expect(icons.manifestAddress(inPage: html, at: page)?.text == "https://example.com/site.webmanifest")
        #expect(icons.manifestAddress(inPage: "<link rel=\"manifest\" href=\"https://other.example/m.json\">", at: page) == nil)
        #expect(icons.manifestAddress(inPage: "<link rel=\"manifest icon\" href=\"/m.json\">", at: page) == nil)
    }

    @Test func readsTheIconsOfAManifestAgainstItsOwnAddress() throws {
        let manifest = try #require(SiteAddress("https://example.com/app/site.webmanifest"))
        let json = """
            {"icons":[{"src":"icons/512.png","sizes":"512x512"},{"src":"/small.png","sizes":"32x32"},
            {"src":"https://other.example/big.png","sizes":"1024x1024"},{"sizes":"256x256"},"text",{"src":7,"sizes":"256x256"}]}
            """
        let expected = try #require(SiteAddress("https://example.com/app/icons/512.png"))
        #expect(icons.candidates(inManifest: Data(json.utf8), at: manifest) == [IconCandidate(declaredSide: 512, address: expected)])
    }

    @Test(arguments: ["", "not json", "[]", "{\"icons\":\"text\"}", "{\"icons\":{}}", "{\"name\":\"x\"}"])
    func findsNothingInAManifestOfAnotherShape(_ json: String) throws {
        #expect(icons.candidates(inManifest: Data(json.utf8), at: page).isEmpty)
    }
}

@Suite struct PNGPictureTests {
    @Test func readsAPNGAndWritesItBackAsAPNG() throws {
        let picture = try #require(PNGPicture(try TestPicture.png(width: 300, height: 200)))
        #expect(picture.width == 300 && picture.height == 200 && !picture.isSquare)
        let bytes = try #require(picture.bytes)
        let again = try #require(PNGPicture(bytes))
        #expect(again.width == 300 && again.height == 200)
    }

    @Test func refusesEverythingThatIsNoPNG() throws {
        #expect(PNGPicture(try TestPicture.bmp(width: 300, height: 300)) == nil)
        #expect(PNGPicture(Data("<html>not a picture</html>".utf8)) == nil)
        #expect(PNGPicture(Data()) == nil)
        #expect(PNGPicture(PNGPicture.firstBytes) == nil)
        #expect(PNGPicture(PNGPicture.firstBytes + Data("<html>not a picture</html>".utf8)) == nil)
        #expect(PNGPicture(try TestPicture.png(width: 64, height: 64).dropLast(40)) == nil)
    }

    @Test func refusesAPictureWithASideOver4096Pixels() throws {
        #expect(PNGPicture(try TestPicture.png(width: 4096, height: 8)) != nil)
        #expect(PNGPicture(try TestPicture.png(width: 4097, height: 8)) == nil)
        #expect(PNGPicture(try TestPicture.png(width: 8, height: 4097)) == nil)
    }

    @Test func whatIsStoredHoldsNothingThatFollowedThePicture() throws {
        let withTail = try TestPicture.png(width: 64, height: 64) + Data("tail that is no picture".utf8)
        let stored = try #require(PNGPicture(withTail)?.bytes)
        #expect(stored.range(of: Data("tail that is no picture".utf8)) == nil)
    }
}

@Suite struct SVGPictureTests {
    private func svg(_ content: String, attributes: String = "viewBox=\"0 0 100 50\"") -> Data {
        Data("<svg xmlns=\"http://www.w3.org/2000/svg\" \(attributes)>\(content)</svg>".utf8)
    }

    private func pixels(of picture: PNGPicture) throws -> PixelCanvas {
        let canvas = try PixelCanvas(width: picture.width, height: picture.height)
        canvas.draw(picture.image)
        return canvas
    }

    @Test func drawsAtFullSizeWhateverSizeTheFileNames() throws {
        for (width, height) in [(10, 5), (100, 50), (20_000, 10_000)] {
            let picture = try #require(SVGPicture.drawn(from: TestPicture.svg(width: width, height: height)))
            #expect(picture.width == 1024 && picture.height == 512)
        }
    }

    @Test func keepsTheTopAtTheTopAndTheRestTransparent() throws {
        let topHalf = svg("<rect width=\"100\" height=\"25\" fill=\"#ff0000\"/>")
        let canvas = try pixels(of: #require(SVGPicture.drawn(from: topHalf)))
        let top = canvas.pixel(column: 512, row: 100)
        #expect(top.red > 200 && top.alpha == 255)
        #expect(canvas.pixel(column: 512, row: 400).alpha == 0)
    }

    @Test func aPictureItLinksToIsNotLoaded() throws {
        let linked = FileManager.default.temporaryDirectory.appendingPathComponent("linked-\(UUID().uuidString).png")
        try TestPicture.png(width: 64, height: 64, colour: TestPicture.white).write(to: linked)
        defer { try? FileManager.default.removeItem(at: linked) }
        let drawn = SVGPicture.drawn(from: svg("<image width=\"100\" height=\"50\" href=\"\(linked.absoluteString)\"/>"))
        let centre = try drawn.map { try pixels(of: $0).pixel(column: 512, row: 256) }
        #expect(centre?.green ?? 0 == 0)
    }

    @Test func refusesEverythingThatIsNoSVG() throws {
        #expect(SVGPicture.drawn(from: Data()) == nil)
        #expect(SVGPicture.drawn(from: Data("<html>not a picture</html>".utf8)) == nil)
        #expect(SVGPicture.drawn(from: Data("words about <svg".utf8)) == nil)
        #expect(SVGPicture.drawn(from: svg("").dropLast(6)) == nil)
        #expect(SVGPicture.drawn(from: try TestPicture.bmp(width: 64, height: 64) + Data("<svg".utf8)) == nil)
    }
}

@Suite struct LogoSourceTests {
    let scene: ProfileScene

    init() throws {
        scene = try ProfileScene()
    }

    private func refusal(of input: String) -> String? {
        do {
            _ = try scene.profiles.findLogo(input)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func file(_ name: String, holding bytes: Data) throws -> String {
        let file = scene.root.appendingPathComponent(name)
        try scene.write(bytes, to: file)
        return file.path
    }

    @Test func takesAPNGFile() throws {
        defer { scene.remove() }
        let path = try file("mine.png", holding: TestPicture.png(width: 300, height: 200))
        guard case .found(let logo) = try scene.profiles.findLogo(path) else {
            Issue.record("the PNG file was not taken")
            return
        }
        #expect(logo.note == "300 x 200 pixels, from the file \(path)")
        #expect(PNGPicture(logo.png)?.width == 300)
    }

    @Test func takesAnSVGFileAndStoresItAsAPNG() throws {
        defer { scene.remove() }
        let path = try file("mine.svg", holding: TestPicture.svg(width: 100, height: 50))
        guard case .found(let logo) = try scene.profiles.findLogo(path) else {
            Issue.record("the SVG file was not taken")
            return
        }
        #expect(logo.note == "1024 x 512 pixels, from the file \(path)")
        #expect(PNGPicture(logo.png)?.width == 1024)
    }

    @Test func takesAFileUnderTheHomeFolderWrittenWithATilde() throws {
        defer { scene.remove() }
        try scene.write(try TestPicture.png(width: 300, height: 300), to: scene.locations.home.appendingPathComponent("mine.png"))
        #expect(refusal(of: "~/mine.png") == nil)
    }

    @Test func refusesFilesThatAreNoUsablePNG() throws {
        defer { scene.remove() }
        #expect(refusal(of: try file("empty.png", holding: Data())) == "that file is empty or larger than 20 MB.")
        #expect(refusal(of: try file("photo.jpg", holding: TestPicture.bmp(width: 300, height: 300)))
            == "that file is not an SVG picture or a PNG picture of 4096 pixels a side at most.")
        #expect(refusal(of: try file("text.png", holding: Data("text".utf8)))
            == "that file is not an SVG picture or a PNG picture of 4096 pixels a side at most.")
        let large = try TestPicture.png(width: 64, height: 64) + Data(count: LogoSource.largestFile)
        #expect(refusal(of: try file("large.png", holding: large)) == "that file is empty or larger than 20 MB.")
    }

    @Test(arguments: [("http://example.com", "only https addresses are used."),
                      ("/no/such/file.png", "there is no such file."),
                      ("./no-such-file.png", "there is no such file."),
                      ("~/no-such-file.png", "there is no such file."),
                      ("~other/file.png", "there is no such file."),
                      ("just words", "that is neither a file nor a website address."),
                      ("localhost", "that is neither a file nor a website address."),
                      ("https://exa mple.com/", "that is not a plain https address."),
                      ("https://localhost/", "that is not a plain https address.")])
    func anInputThatCannotBeUsedIsAnErrorAndAsksNoSite(_ input: String, _ reason: String) {
        defer { scene.remove() }
        #expect(refusal(of: input) == reason)
        #expect(scene.unreachableSites.asked.isEmpty)
    }

    @Test func aSiteThatGivesNoAnswerAtAllIsAnErrorToo() {
        defer { scene.remove() }
        #expect(refusal(of: "example.com/start") == "example.com gave no answer that could be read.")
        #expect(scene.unreachableSites.asked == ["https://example.com/start", "https://example.com/apple-touch-icon.png"])
        #expect(scene.shown.contains("The page could not be read. Trying the usual icon address."))
    }

    @Test func onlyASiteThatAnswersButHasNoUsableIconIsNotAnError() throws {
        defer { scene.remove() }
        let stub = StubbedSite()
        stub.serve(stub.home + "/", .page("<html><head><title>No icons here</title></head></html>"))
        scene.sites = stub.fetcher
        guard case .nothingSuitable(let reason) = try scene.profiles.findLogo(stub.root) else {
            Issue.record("the site without an icon did not give that outcome")
            return
        }
        #expect(reason == "no square PNG icon of at least 128 pixels was found on \(stub.root).")
    }
}
