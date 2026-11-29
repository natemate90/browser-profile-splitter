import Foundation

enum LauncherIdentifier {
    static let start = "local.brave-profile."

    static func of(_ profile: ProfileName) -> String {
        start + profile.text.replacingOccurrences(of: " ", with: "-")
    }
}
