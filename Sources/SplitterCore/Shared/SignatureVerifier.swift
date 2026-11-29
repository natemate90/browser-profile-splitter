import Foundation
import Security

struct CodeSigner: Equatable {
    let team: String?
    let identifier: String?
}

protocol SignatureVerifier {
    func verify(_ code: URL, meeting requirement: SigningRequirement) throws
    func signer(of code: URL) -> CodeSigner?
}

struct CodeSignatureVerifier: SignatureVerifier {
    func verify(_ code: URL, meeting requirement: SigningRequirement) throws {
        let status = SecStaticCodeCheckValidity(try staticCode(at: code), flags(for: requirement), try compiled(requirement))
        guard status == errSecSuccess else {
            throw problem("the code signature is not valid or does not meet the signing requirement", status)
        }
    }

    func signer(of code: URL) -> CodeSigner? {
        var facts: CFDictionary?
        guard let code = try? staticCode(at: code),
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &facts) == errSecSuccess,
              let facts = facts as? [String: Any] else { return nil }
        return CodeSigner(team: facts[kSecCodeInfoTeamIdentifier as String] as? String,
                          identifier: facts[kSecCodeInfoIdentifier as String] as? String)
    }

    func compiled(_ requirement: SigningRequirement) throws -> SecRequirement {
        var compiled: SecRequirement?
        let status = SecRequirementCreateWithString(requirement.text as CFString, [], &compiled)
        guard status == errSecSuccess, let compiled else {
            throw problem("the signing requirement cannot be read", status)
        }
        return compiled
    }

    private func flags(for requirement: SigningRequirement) -> SecCSFlags {
        let depth = requirement.isCheckedStrictly ? kSecCSStrictValidate : kSecCSCheckNestedCode
        return SecCSFlags(rawValue: depth | kSecCSCheckAllArchitectures)
    }

    private func staticCode(at place: URL) throws -> SecStaticCode {
        var code: SecStaticCode?
        let status = SecStaticCodeCreateWithPath(place as CFURL, [], &code)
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
