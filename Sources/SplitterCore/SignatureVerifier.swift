import Foundation
import Security

protocol SignatureVerifier {
    func verifySignedByBrave(_ app: URL) throws
}

struct CodeSignatureVerifier: SignatureVerifier {
    func verifySignedByBrave(_ app: URL) throws {
        let code = try staticCode(at: app)
        let status = SecStaticCodeCheckValidity(code, nestedCodeInEveryArchitecture, try braveRequirement())
        guard status == errSecSuccess else {
            throw problem("the code signature is not a valid Developer ID signature of Brave", status)
        }
    }

    func braveRequirement() throws -> SecRequirement {
        var requirement: SecRequirement?
        let status = SecRequirementCreateWithString(Brave.developerIDRequirement as CFString, [], &requirement)
        guard status == errSecSuccess, let requirement else {
            throw problem("the signing requirement cannot be read", status)
        }
        return requirement
    }

    private var nestedCodeInEveryArchitecture: SecCSFlags {
        SecCSFlags(rawValue: kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
    }

    private func staticCode(at app: URL) throws -> SecStaticCode {
        var code: SecStaticCode?
        let status = SecStaticCodeCreateWithPath(app as CFURL, [], &code)
        guard status == errSecSuccess, let code else {
            throw problem("the code signature cannot be read", status)
        }
        return code
    }

    private func problem(_ summary: String, _ status: OSStatus) -> Problem {
        let reason = SecCopyErrorMessageString(status, nil) as String? ?? "no reason given"
        return Problem("\(summary): \(reason) (\(status)).")
    }
}
