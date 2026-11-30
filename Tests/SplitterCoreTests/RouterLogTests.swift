import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ClickLogTests {
    let scene: ProfileScene
    let places: RouterPlaces
    let time = Date(timeIntervalSince1970: 1_900_000_000)

    init() throws {
        scene = try ProfileScene()
        places = RouterPlaces(locations: scene.locations)
    }

    private var stamp: String { Timestamp.readable(time) }

    private func click(_ link: String) -> Click {
        Click(link: link, copy: "Brave Work", found: "record", way: "1", outcome: "sent-front-yes", picked: "none",
              rule: .none)
    }

    @Test func aLineKeepsTheFormatTheTroubleshootingPageDescribes() {
        defer { scene.remove() }
        #expect(click("https://example.com").line(at: time)
            == "\(stamp) link=https://example.com copy=\"Brave Work\" found=record way=1 "
            + "outcome=sent-front-yes picked=none rule=none\n")
        #expect(stamp.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}/#) != nil)
    }

    @Test func theRuleFieldCanOnlyHoldOneOfThreeWords() {
        defer { scene.remove() }
        #expect([RuleMatch.site, .none, .missingProfile].map(\.rawValue) == ["site", "none", "missing-profile"])
    }

    @Test func appendsToTheLogAndKeepsTheNewestLineInLastClick() {
        defer { scene.remove() }
        let log = ClickLog(places: places)
        log.record(click("https://example.com"), at: time)
        log.record(click("file://"), at: time)
        let first = click("https://example.com").line(at: time)
        let second = click("file://").line(at: time)
        #expect(scene.text(of: places.log) == first + second)
        #expect(scene.text(of: places.lastClick) == second)
        #expect(scene.permissions(of: places.log) == 0o600)
        #expect(scene.permissions(of: places.lastClick) == 0o600)
        #expect(scene.permissions(of: places.folder) == 0o700)
        #expect(places.log.path.hasSuffix("/BraveProfiles/router/router.log"))
        #expect(places.lastClick.path.hasSuffix("/BraveProfiles/router/last-click"))
    }

    @Test func aLogAboveHalfAMegabyteIsSetAsideOnce() throws {
        defer { scene.remove() }
        try scene.write(String(repeating: "x", count: 512 * 1024 + 1), to: places.log)
        try scene.write("older", to: places.earlierLog)
        ClickLog(places: places).record(click("https://example.com"), at: time)
        #expect(scene.text(of: places.earlierLog)?.count == 512 * 1024 + 1)
        #expect(scene.text(of: places.log) == click("https://example.com").line(at: time))
        #expect(places.earlierLog.lastPathComponent == "router.log.1")
    }
}

@Suite struct FrontmostBraveTests {
    final class FakeLsappinfo: ToolRunner {
        var answers: [String: String] = [:]
        private(set) var asked: [[String]] = []

        func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
            asked.append(arguments)
            guard tool.path == "/usr/bin/lsappinfo", let answer = answers[arguments.joined(separator: " ")] else {
                return ToolResult(exitStatus: 1, output: "")
            }
            return ToolResult(exitStatus: 0, output: answer)
        }
    }

    private let lsappinfo = FakeLsappinfo()

    private func listApps() {
        lsappinfo.answers["visibleProcessList"] = "ASN:0x0-0x1: \"Finder\" ASN:0x0-0x2: \"Brave Browser\" ASN:0x0-0x3: \"Brave Browser\""
        lsappinfo.answers["info -only pid ASN:0x0-0x1:"] = "\"pid\"=11\n"
        lsappinfo.answers["info -only pid ASN:0x0-0x2:"] = "\"pid\"=22\n"
        lsappinfo.answers["info -only pid ASN:0x0-0x3:"] = "\"pid\" = 33\n"
    }

    @Test func readsSerialNumbersAndTheProcessNumberFromWhatLsappinfoPrints() {
        let list = "ASN:0x0-0x1b01b-\"Finder\": ASN:0x0-0x2c02c-\"Brave Browser\": other ASN:0xAB-0xcd:"
        #expect(FrontmostBrave.serialNumbers(in: list) == ["ASN:0x0-0x1b01b", "ASN:0x0-0x2c02c", "ASN:0xAB-0xcd"])
        #expect(FrontmostBrave.serialNumbers(in: "nothing here").isEmpty)
        #expect(FrontmostBrave.processNumber(in: "\"pid\"=4242\n") == 4242)
        #expect(FrontmostBrave.processNumber(in: "\"pid\" = 17") == 17)
        #expect(FrontmostBrave.processNumber(in: "\"name\"=\"x\"") == nil)
    }

    @Test func theFirstWantedProcessInFrontToBackOrderIsTheFrontmost() {
        listApps()
        let frontmost = FrontmostBrave(tools: lsappinfo)
        #expect(frontmost.process(among: [33, 22]) == 22)
        #expect(frontmost.process(among: [33]) == 33)
        #expect(frontmost.process(among: [99]) == nil)
    }

    @Test func onlyBravesAreAskedForTheirProcessWhenLsappinfoCanNameThem() {
        listApps()
        lsappinfo.answers["find bundleid=com.brave.Browser"] = "ASN:0x0-0x3: ASN:0x0-0x2:"
        #expect(FrontmostBrave(tools: lsappinfo).process(among: [33]) == 33)
        #expect(!lsappinfo.asked.contains(["info", "-only", "pid", "ASN:0x0-0x1:"]))
        #expect(lsappinfo.asked.first == ["visibleProcessList"])
    }

    @Test func noAnswerFromLsappinfoMeansNoFrontmost() {
        #expect(FrontmostBrave(tools: lsappinfo).process(among: [22]) == nil)
        #expect(lsappinfo.asked == [["visibleProcessList"]])
    }

    @Test func aToolThatGivesNoAnswerInTimeIsGivenUp() {
        let started = Date()
        let slow = ProcessToolRunner(secondsToWait: 0.3)
        #expect(throws: (any Error).self) { try slow.run(URL(fileURLWithPath: "/bin/sleep"), ["20"]) }
        #expect(Date().timeIntervalSince(started) < 15)
        #expect((try? slow.run(URL(fileURLWithPath: "/bin/echo"), ["quick"]))?.output == "quick\n")
    }
}
