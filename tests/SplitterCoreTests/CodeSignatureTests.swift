import Foundation
import Testing
@testable import SplitterCore

@Suite struct CodeSignatureVerifierTests {
    let home: TestHome
    let verifier = CodeSignatureVerifier()

    init() throws {
        home = try TestHome()
    }

    private var app: URL { home.root.appendingPathComponent("Brave Browser.app", isDirectory: true) }

    private func makeBundleClaimingToBeBrave() throws {
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let executable = contents.appendingPathComponent("MacOS/Brave Browser")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executable)
        let facts = ["CFBundleExecutable": "Brave Browser", "CFBundleIdentifier": Brave.bundleIdentifier,
                     "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "159.1.101.5"]
        let plist = try PropertyListSerialization.data(fromPropertyList: facts, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
    }

    private func signAdHoc() throws -> Int32 {
        let codesign = URL(fileURLWithPath: "/usr/bin/codesign")
        return try ProcessToolRunner().run(codesign, ["--force", "--sign", "-", app.path]).exitStatus
    }

    @Test func theRequirementTextCompiles() throws {
        defer { home.remove() }
        _ = try verifier.braveRequirement()
    }

    @Test func refusesAFolderWithoutASignature() throws {
        defer { home.remove() }
        try makeBundleClaimingToBeBrave()
        #expect(throws: Problem.self) { try verifier.verifySignedByBrave(app) }
    }

    @Test func refusesAnAdHocSignedBundleThatClaimsBravesIdentifier() throws {
        defer { home.remove() }
        try makeBundleClaimingToBeBrave()
        try #require(try signAdHoc() == 0)
        #expect(throws: Problem.self) { try verifier.verifySignedByBrave(app) }
    }

    @Test func refusesAPathThatDoesNotExist() {
        defer { home.remove() }
        #expect(throws: Problem.self) { try verifier.verifySignedByBrave(app) }
    }
}

@Suite struct ProcessToolRunnerTests {
    @Test func returnsTheExitStatusAndWhatTheToolPrinted() throws {
        let result = try ProcessToolRunner().run(URL(fileURLWithPath: "/bin/echo"), ["Work", "Client A"])
        #expect(result.exitStatus == 0)
        #expect(result.output == "Work Client A\n")
    }

    @Test func reportsAFailingExitStatus() throws {
        #expect(try ProcessToolRunner().run(URL(fileURLWithPath: "/usr/bin/false"), []).exitStatus == 1)
    }
}
