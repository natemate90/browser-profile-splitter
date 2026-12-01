import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

private func refusal<Outcome>(_ work: () throws -> Outcome) -> String? {
    do {
        _ = try work()
        return nil
    } catch {
        return error.localizedDescription
    }
}

@Suite struct RulesCSVTests {
    let scene: ProfileScene
    let settings: RouterSettings
    let file: URL
    let csv: URL

    init() throws {
        scene = try ProfileScene()
        settings = RouterSettings(folder: scene.locations.router)
        file = scene.locations.router.appendingPathComponent("rules")
        csv = scene.outside.appendingPathComponent("rules.csv")
    }

    private func rule(_ site: String, _ names: String...) throws -> SiteRule {
        try SiteRule(site: SitePattern(site), profiles: names.map { try scene.name($0) })
    }

    private func add(_ text: String, to shown: [SiteRule] = []) throws -> RulesAdded {
        try scene.write(text, to: csv)
        return try settings.addRules(fromCSV: csv, to: shown)
    }

    @Test func exportThenImportGivesTheSameRules() throws {
        defer { scene.remove() }
        let first = try rule("example.com/a,b;c", "Work ", "Client A")
        let rules = [first, try rule("example.com", "Personal"), first, try rule("example.org/'~", "Client A", "Work")]
        try settings.setRules(rules, replacing: [])
        try scene.write("old", to: csv)
        try settings.exportRules(rules, toCSV: csv)
        #expect(scene.text(of: csv) == "\"example.com/a,b;c\",Work ,Client A\r\nexample.com,Personal\r\n"
            + "\"example.com/a,b;c\",Work ,Client A\r\nexample.org/'~,Client A,Work\r\n")
        #expect(scene.permissions(of: csv) == 0o600 && settings.rules == rules)
        try settings.setRules([], replacing: rules)
        #expect(try settings.addRules(fromCSV: csv, to: []) == RulesAdded(added: 4, alreadyThere: 0))
        #expect(settings.rules == rules)
    }

    @Test func importedRulesComeAfterTheExistingOnesInTheOrderOfTheFile() throws {
        defer { scene.remove() }
        let stored = [try rule("z.example", "Work")]
        try settings.setRules(stored, replacing: [])
        let added = try add("https://B.example/,Personal,Not Installed\na.example,Work\n", to: stored)
        #expect(added == RulesAdded(added: 2, alreadyThere: 0))
        #expect(settings.rules
            == stored + [try rule("b.example", "Personal", "Not Installed"), try rule("a.example", "Work")])
    }

    @Test func importingTheSameFileTwiceAddsNothingTheSecondTime() throws {
        defer { scene.remove() }
        let text = "a.example,Work,Personal\nb.example,Work\n"
        #expect(try add(text) == RulesAdded(added: 2, alreadyThere: 0))
        let stored = settings.rules
        #expect(try add(text, to: stored) == RulesAdded(added: 0, alreadyThere: 2))
        #expect(settings.rules == stored)
        let other = try add("a.example,Personal,Work\nb.example,Work\n", to: stored)
        #expect(other == RulesAdded(added: 1, alreadyThere: 1))
        #expect(settings.rules == stored + [try rule("a.example", "Personal", "Work")])
    }

    @Test(arguments: [",", ";"])
    func emptyCellsAtTheEndAndEmptyRowsAreIgnored(_ separator: String) throws {
        defer { scene.remove() }
        let text = "a.example,Work,,\r\n,,,\r\n\r\nb.example,Work,Personal,\"\"\r\n,,,\r\n"
        _ = try add(text.replacingOccurrences(of: ",", with: separator))
        #expect(settings.rules == [try rule("a.example", "Work"), try rule("b.example", "Work", "Personal")])
    }

    @Test(arguments: ["example.com/a,b;Work;Personal\nexample.com;Work;", "\"example.com/a,b\";\"Work\";Personal\nexample.com;Work",
                      "\"example.com/a,b\",Work,Personal\nexample.com,Work", "\"example.com/a,b\",Work,Personal,\r\nexample.com,Work,,"])
    func commasAndSemicolonsBothWorkAndOneInAPathIsNotMistakenForTheOther(_ text: String) throws {
        defer { scene.remove() }
        _ = try add(text)
        #expect(settings.rules == [try rule("example.com/a,b", "Work", "Personal"), try rule("example.com", "Work")])
    }

    @Test func aSemicolonInAPathStaysInThePath() throws {
        defer { scene.remove() }
        _ = try add("example.com/a;b,Work")
        #expect(settings.rules == [try rule("example.com/a;b", "Work")])
        #expect(refusal { try add("example.com/a;b,Work\nexample.org;Work", to: settings.rules) }?
            .hasPrefix("row 2 has a problem") == true)
    }

    @Test(arguments: [("Site,Profile\nexample.com,Work", "row 1", "host name"),
                      ("a.example,Work\n*.example.com,Work", "row 2", "wildcards"),
                      ("a.example,Work\n\n,,\nb.example", "row 4", "at least one profile"),
                      ("a.example,Work\nexample.com/c;d", "row 2", "at least one profile"),
                      ("a.example,Work\n,Work", "row 2", "type a site"),
                      ("a.example,\"Work\n\",Work", "row 1", "a profile name may only hold"),
                      ("\"a.example\n\",Work\nb.example,../Work", "row 2", "a profile name may only hold"),
                      ("a.example,Work,,Personal", "row 1", "empty cell before a profile"),
                      ("a.example,Work,Work", "row 1", "each profile only once"),
                      ("a.example,Work\nb.example,=Work", "row 2", "a profile name may only hold"),
                      ("a.example,Wo\u{0}rk", "row 1", "a profile name may only hold"),
                      ("a.exam\u{7}ple,Work", "row 1", "control characters"),
                      ("a.example,Work\nb.example,\"Work", "row 2", "quotation marks"),
                      ("a.example,Work\nb.example,Work ", "row 2", "ends with a space")])
    func oneBadRowStopsTheWholeImportAndIsNamed(_ text: String, _ row: String, _ reason: String) throws {
        defer { scene.remove() }
        let stored = [try rule("z.example", "Work")]
        try settings.setRules(stored, replacing: [])
        let before = scene.text(of: file)
        let message = refusal { try add(text, to: stored) } ?? ""
        #expect(message.hasPrefix(row + " has a problem, so no rules were added: ") && message.contains(reason))
        #expect(scene.text(of: file) == before)
    }

    @Test(arguments: ["", "\u{FEFF}", "\n\n", ",,\r\n,,\r\n", ";;\n"])
    func aFileWithoutRulesIsRefused(_ text: String) {
        defer { scene.remove() }
        #expect(refusal { try add(text) } == "the CSV file holds no rules.")
        #expect(!scene.exists(file))
    }

    @Test func textThatIsNotUTF8AndAFileThatIsMissingOrALinkAreRefused() throws {
        defer { scene.remove() }
        #expect(refusal { try settings.addRules(fromCSV: csv, to: []) } == "the CSV file cannot be read.")
        try scene.write(Data(Array("a.example,Work\nb.example,W".utf8) + [0xF6]), to: csv)
        #expect(refusal { try settings.addRules(fromCSV: csv, to: []) }
            == "the CSV file cannot be read as UTF-8 text.")
        let link = scene.outside.appendingPathComponent("link.csv")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: csv)
        #expect(refusal { try settings.addRules(fromCSV: link, to: []) } == "the CSV file cannot be read.")
        #expect(!scene.exists(file))
    }

    @Test func aFileOfExactlyOneMegabyteIsImportedAndOneByteMoreIsNot() throws {
        defer { scene.remove() }
        let start = "example.com/", end = ",Work" + String(repeating: ",", count: 20) + "\n"
        let path = String(repeating: "a", count: 1024 - start.count - end.count)
        let text = String(repeating: start + path + end, count: 1024)
        #expect(text.utf8.count == 1_048_576)
        #expect(refusal { try add(text + "\n") } == "the CSV file is larger than 1 MB.")
        #expect(!scene.exists(file))
        #expect(try add(text) == RulesAdded(added: 1024, alreadyThere: 0))
        #expect(settings.rules == Array(repeating: try rule(start + path, "Work"), count: 1024))
    }

    @Test func anEnormousFileIsRefusedBeforeItIsRead() throws {
        defer { scene.remove() }
        try scene.write("a.example,Work\n", to: csv)
        let handle = try FileHandle(forWritingTo: csv)
        try handle.truncate(atOffset: 1 << 36)
        try handle.close()
        #expect(refusal { try settings.addRules(fromCSV: csv, to: []) } == "the CSV file is larger than 1 MB.")
    }

    @Test func anImportThatWouldMakeTheRulesFileTooLargeChangesNothing() throws {
        defer { scene.remove() }
        let stored = Array(repeating: try rule("example.com/" + String(repeating: "a", count: 1001), "Work"), count: 1024)
        try settings.setRules(stored, replacing: [])
        #expect(refusal { try add("a.example,Work\n", to: stored) } == "rules would be larger than 1048576 bytes.")
        #expect(settings.rules == stored)
    }

    @Test func aLineThatCannotBeReadStopsImportAndExport() throws {
        defer { scene.remove() }
        let text = "site\ta.example\tWork\nnot a rule\n"
        try scene.write(text, to: file)
        let readable = [try rule("a.example", "Work")]
        #expect(refusal { try settings.exportRules(readable, toCSV: csv) }?.contains("some lines in") == true)
        #expect(!scene.exists(csv))
        #expect(refusal { try add("b.example,Work", to: readable) }?.contains("some lines in") == true)
        #expect(scene.text(of: file) == text)
    }

    @Test func rulesThatChangedSinceTheyWereShownStopImportAndExport() throws {
        defer { scene.remove() }
        let stored = [try rule("a.example", "Work")]
        try settings.setRules(stored, replacing: [])
        #expect(refusal { try settings.exportRules([], toCSV: csv) }?.contains("changed in the meantime") == true)
        #expect(!scene.exists(csv))
        #expect(refusal { try add("b.example,Work") }?.contains("changed in the meantime") == true)
        let gone = [try rule("c.example", "Work")]
        #expect(refusal { try add("c.example,Work", to: gone) }?.contains("changed in the meantime") == true)
        #expect(settings.rules == stored)
    }

    @Test(arguments: ["=", "+", "-", "@", "\t", "\r"])
    func noExportedCellCanStartAsAFormula(_ start: String) throws {
        defer { scene.remove() }
        #expect(ProfileName(start + "Work") == nil)
        #expect((try? SitePattern(start + "example.com"))?.text.hasPrefix(start) != true)
        let site = "example.com/a;\(start)1+1;b"
        if ["\t", "\r"].contains(start) {
            #expect(throws: (any Error).self) { try SitePattern(site) }
            return
        }
        let exported = [try rule(site, "Work")]
        try settings.setRules(exported, replacing: [])
        try scene.write("old", to: csv)
        try settings.exportRules(exported, toCSV: csv)
        #expect(scene.text(of: csv) == "\"example.com/a;\(start)1+1;b\",Work\r\n")
        try settings.setRules([], replacing: exported)
        #expect(try settings.addRules(fromCSV: csv, to: []) == RulesAdded(added: 1, alreadyThere: 0))
        #expect(settings.rules == exported)
    }
}
