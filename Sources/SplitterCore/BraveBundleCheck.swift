import Foundation

struct BraveBundleCheck {
    let verifier: SignatureVerifier

    func requireGenuineBrave(at app: URL) throws {
        guard Files.isFolderNotLink(app) else {
            throw Problem("\(app.path) is a link or not a folder.")
        }
        guard try FileManager.default.contentsOfDirectory(atPath: app.path) == ["Contents"] else {
            throw Problem("\(app.path) holds more than its Contents folder.")
        }
        guard Files.isFolderNotLink(app.appendingPathComponent("Contents")) else {
            throw Problem("the Contents folder of \(app.path) is a link or not a folder.")
        }
        try verifier.verifySignedByBrave(app)
    }
}
