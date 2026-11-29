import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ProfileNameTests {
    @Test(arguments: ["Work", "Personal", "Client A", "a", "9 to 5", "Client-A", String(repeating: "a", count: 31)])
    func acceptsValidNames(_ text: String) {
        #expect(ProfileName(text)?.text == text)
    }

    @Test(arguments: ["", " Work", "-Work", "Work\n", "Work/..", "Wörk", "Work_1", "Work.app",
                      String(repeating: "a", count: 32)])
    func refusesInvalidNames(_ text: String) {
        #expect(ProfileName(text) == nil)
    }

    @Test func readsTheNameNextToTheLauncherExecutable() throws {
        let home = try TestHome()
        defer { home.remove() }
        let launcher = home.root.appendingPathComponent("Brave Work.app/Contents", isDirectory: true)
        let executable = launcher.appendingPathComponent("MacOS/launch")
        try home.write("Work", to: launcher.appendingPathComponent("Resources/profile-name"))
        #expect(try ProfileName.ofLauncher(executable: executable).text == "Work")
    }

    @Test func stopsWhenTheLauncherHasNoNameOrABadOne() throws {
        let home = try TestHome()
        defer { home.remove() }
        let launcher = home.root.appendingPathComponent("Brave Work.app/Contents", isDirectory: true)
        let executable = launcher.appendingPathComponent("MacOS/launch")
        #expect(throws: Problem.self) { try ProfileName.ofLauncher(executable: executable) }
        try home.write("Work\n", to: launcher.appendingPathComponent("Resources/profile-name"))
        #expect(throws: Problem.self) { try ProfileName.ofLauncher(executable: executable) }
        try home.write(String(repeating: "a", count: 100), to: launcher.appendingPathComponent("Resources/profile-name"))
        #expect(throws: Problem.self) { try ProfileName.ofLauncher(executable: executable) }
    }
}

@Suite struct VersionTests {
    @Test(arguments: [("159.1.101.9", "159.1.101.5"), ("1.10", "1.9"), ("2", "1.99.99"), ("1.0.1", "1"),
                      ("1.2.0.1", "1.02"), ("99999999999999999999999", "99999999999999999999998")])
    func recognisesTheNewerVersion(_ newer: String, _ older: String) throws {
        let newer = try #require(Version(newer))
        let older = try #require(Version(older))
        #expect(Version.isNewer(newer, than: older))
        #expect(!Version.isNewer(older, than: newer))
    }

    @Test(arguments: [("1.2", "1.2"), ("1", "1.0.0"), ("1.02", "1.2"), ("007", "7")])
    func equalVersionsAreNotNewer(_ one: String, _ other: String) throws {
        let one = try #require(Version(one))
        let other = try #require(Version(other))
        #expect(!Version.isNewer(one, than: other))
        #expect(!Version.isNewer(other, than: one))
        #expect(one == other)
    }

    @Test(arguments: ["", ".", "1.", ".1", "1..2", "1.2a", "v1", "1 2", "-1", "1.2\n"])
    func refusesTextThatIsNotDottedNumbers(_ text: String) {
        #expect(Version(text) == nil)
    }

    @Test func anUnreadableVersionIsNeverNewerOrOlder() {
        #expect(!Version.isNewer(nil, than: Version("1")))
        #expect(!Version.isNewer(Version("1"), than: nil))
    }

    @Test func readsTheVersionFromAnApp() throws {
        let home = try TestHome()
        defer { home.remove() }
        let app = home.root.appendingPathComponent("Some.app", isDirectory: true)
        #expect(Version.ofApp(at: app) == nil)
        try home.makeApp(at: app, version: "158.1.100.59")
        #expect(Version.ofApp(at: app)?.description == "158.1.100.59")
        try home.makeApp(at: app, version: "not a version")
        #expect(Version.ofApp(at: app) == nil)
    }
}
