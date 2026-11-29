import Foundation

struct ProfileName: Equatable {
    static let longestLength = 31

    let text: String

    init?(_ text: String) {
        let characters = Array(text.unicodeScalars)
        guard let first = characters.first, characters.count <= ProfileName.longestLength,
              ProfileName.isLetterOrDigit(first),
              characters.dropFirst().allSatisfy(ProfileName.isAllowedAfterFirst) else { return nil }
        self.text = text
    }

    var appFileName: String { "\(Brave.profileAppNameStart)\(text).app" }

    init?(appFileName: String) {
        guard appFileName.hasPrefix(Brave.profileAppNameStart), appFileName.hasSuffix(".app") else { return nil }
        self.init(String(appFileName.dropFirst(Brave.profileAppNameStart.count).dropLast(".app".count)))
    }

    static func ofLauncher(executable: URL) throws -> ProfileName {
        let nameFile = executable
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/profile-name")
        guard Files.isFile(nameFile), let bytes = FileManager.default.contents(atPath: nameFile.path) else {
            throw Problem("the launcher has no profile name.")
        }
        guard let text = String(data: bytes.prefix(64), encoding: .utf8), let name = ProfileName(text) else {
            throw Problem("the profile name is not valid.")
        }
        return name
    }

    private static func isAllowedAfterFirst(_ character: Unicode.Scalar) -> Bool {
        isLetterOrDigit(character) || character == " " || character == "-"
    }

    private static func isLetterOrDigit(_ character: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(character) || ("A"..."Z").contains(character) || ("0"..."9").contains(character)
    }
}
