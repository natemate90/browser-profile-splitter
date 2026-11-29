import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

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

    @Test(arguments: [Brave.developerIDApp, Brave.notarizedApp, Brave.notarizedDiskImage])
    func everyRequirementTextCompiles(_ requirement: SigningRequirement) throws {
        defer { home.remove() }
        _ = try verifier.compiled(requirement)
    }

    @Test func theRequirementTextsAreTheOnesTheBashScriptsUse() {
        defer { home.remove() }
        let developerID = "anchor apple generic and identifier \"com.brave.Browser\" and "
            + "certificate 1[field.1.2.840.113635.100.6.2.6] exists and "
            + "certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"KL8N8XSYF4\""
        #expect(Brave.developerIDApp == SigningRequirement(text: developerID, isCheckedStrictly: false))
        #expect(Brave.notarizedApp == SigningRequirement(text: developerID + " and notarized", isCheckedStrictly: false))
        #expect(Brave.notarizedDiskImage.text == developerID.replacingOccurrences(of: "identifier \"com.brave.Browser\" and ", with: "")
            + " and notarized")
        #expect(Brave.notarizedDiskImage.isCheckedStrictly)
    }

    @Test(arguments: [Brave.developerIDApp, Brave.notarizedApp])
    func refusesAFolderWithoutASignature(_ requirement: SigningRequirement) throws {
        defer { home.remove() }
        try makeBundleClaimingToBeBrave()
        #expect(throws: Problem.self) { try verifier.verify(app, meeting: requirement) }
        #expect(verifier.signer(of: app)?.team == nil)
    }

    @Test(arguments: [Brave.developerIDApp, Brave.notarizedApp])
    func refusesAnAdHocSignedBundleThatClaimsBravesIdentifier(_ requirement: SigningRequirement) throws {
        defer { home.remove() }
        try makeBundleClaimingToBeBrave()
        try #require(try signAdHoc() == 0)
        #expect(throws: Problem.self) { try verifier.verify(app, meeting: requirement) }
        #expect(verifier.signer(of: app) == CodeSigner(team: nil, identifier: Brave.bundleIdentifier))
    }

    @Test func refusesAPathThatDoesNotExist() {
        defer { home.remove() }
        #expect(throws: Problem.self) { try verifier.verify(app, meeting: Brave.developerIDApp) }
        #expect(verifier.signer(of: app) == nil)
    }

    @Test func refusesAFileWithoutASignatureAsDiskImage() throws {
        defer { home.remove() }
        let image = home.root.appendingPathComponent(Brave.diskImageFileName)
        try home.write("not a signed image", to: image)
        #expect(throws: Problem.self) { try verifier.verify(image, meeting: Brave.notarizedDiskImage) }
        #expect(verifier.signer(of: image)?.team == nil)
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
