import Foundation

struct AdHocSigning {
    static let codesign = URL(fileURLWithPath: "/usr/bin/codesign")

    let tools: ToolRunner
    let verifier: SignatureVerifier

    func sign(_ app: URL, called name: String) throws {
        let result = try tools.run(AdHocSigning.codesign, ["--force", "--sign", "-", "--strip-disallowed-xattrs", app.path])
        guard result.exitStatus == 0 else {
            throw Problem("\(name) could not be signed. codesign said: \(PrintableText.cleaned(result.output)).")
        }
    }
}
