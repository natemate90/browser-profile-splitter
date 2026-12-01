import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct RememberedRulesTests {
    let scene: ProfileScene
    let settings: RouterSettings
    let file: URL
    let text = "site\texample.com\tKiosk\n"

    init() throws {
        scene = try ProfileScene()
        settings = RouterSettings(folder: scene.locations.router)
        file = scene.locations.router.appendingPathComponent("rules")
    }

    private func write(_ text: String) throws {
        try scene.write(text, to: file)
        try FileManager.default.setAttributes([.modificationDate: scene.now], ofItemAtPath: file.path)
        #expect(Files.lastChange(of: file) == scene.now)
    }

    private func remembered() throws -> RememberedRules {
        try write(text)
        var rules = RememberedRules()
        #expect(rules.current(in: settings).map(\.line) == ["site\texample.com\tKiosk"])
        #expect(rules.current(in: settings) == settings.rules)
        return rules
    }

    @Test func aChangeThatKeepsTheSizeAndTheDateCountsAtOnce() throws {
        defer { scene.remove() }
        var rules = try remembered()
        try write("site\texample.org\tKiosk\n")
        #expect(Files.size(of: file) == text.utf8.count)
        #expect(rules.current(in: settings).map(\.line) == ["site\texample.org\tKiosk"])
    }

    @Test func textThatOnlyLooksTheSameCountsAsAChange() throws {
        defer { scene.remove() }
        var rules = try remembered()
        let lookalike = text.replacingOccurrences(of: "K", with: "\u{212A}")
        #expect(lookalike == text && !lookalike.utf8.elementsEqual(text.utf8))
        try scene.write(lookalike, to: file)
        #expect(rules.current(in: settings).isEmpty && settings.rules.isEmpty)
    }

    @Test func aRemovedFileCountsAtOnceAndSoDoesItsReturn() throws {
        defer { scene.remove() }
        var rules = try remembered()
        try FileManager.default.removeItem(at: file)
        #expect(rules.current(in: settings).isEmpty)
        try scene.write(text, to: file)
        #expect(rules.current(in: settings) == settings.rules && !settings.rules.isEmpty)
    }

    @Test func aFileThatCanNoLongerBeReadGivesNoRules() throws {
        defer { scene.remove() }
        var rules = try remembered()
        try scene.setPermissions(0, of: file)
        #expect(rules.current(in: settings).isEmpty)
        try scene.setPermissions(0o600, of: file)
        #expect(!rules.current(in: settings).isEmpty)
        try scene.write(Data(Array(text.utf8) + [0xFF]), to: file)
        #expect(rules.current(in: settings).isEmpty)
    }

    @Test func aFileThatBecomesTooLargeOrALinkGivesNoRules() throws {
        defer { scene.remove() }
        var rules = try remembered()
        try scene.write(text + String(repeating: "\n", count: 1_048_576), to: file)
        #expect(rules.current(in: settings).isEmpty)
        rules = try remembered()
        let target = scene.outside.appendingPathComponent("rules")
        try scene.write(text, to: target)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        #expect(rules.current(in: settings).isEmpty)
    }
}
