import Foundation

struct SigningRequirement: Equatable {
    static let applesRoot = "anchor apple generic"

    let text: String
    let isCheckedStrictly: Bool

    static func developerID(identifier: String, team: String, isCheckedStrictly: Bool) -> SigningRequirement {
        let conditions = [applesRoot, "identifier \"\(identifier)\""] + signedWithDeveloperID(of: team)
        return SigningRequirement(text: allOf(conditions), isCheckedStrictly: isCheckedStrictly)
    }

    static func signedWithDeveloperID(of team: String) -> [String] {
        [
            "certificate 1[field.1.2.840.113635.100.6.2.6] exists",
            "certificate leaf[field.1.2.840.113635.100.6.1.13] exists",
            "certificate leaf[subject.OU] = \"\(team)\"",
        ]
    }

    static func allOf(_ conditions: [String]) -> String {
        conditions.joined(separator: " and ")
    }
}
