import Foundation

public struct ProfileName: Equatable {
    public static let longestLength = 31
    public static let rule = "name may only hold letters, digits, spaces and dashes, 31 characters at most."

    public let text: String

    public init?(_ text: String) {
        guard ProfileName.isPlainWording(text, atMost: ProfileName.longestLength) else { return nil }
        self.text = text
    }

    static func isPlainWording(_ text: String, atMost longestLength: Int) -> Bool {
        let characters = Array(text.unicodeScalars)
        guard let first = characters.first, characters.count <= longestLength else { return false }
        return isLetterOrDigit(first) && characters.dropFirst().allSatisfy(isAllowedAfterFirst)
    }

    public var appFileName: String { "\(Brave.profileAppNameStart)\(text).app" }

    public init?(appFileName: String) {
        guard appFileName.hasPrefix(Brave.profileAppNameStart), appFileName.hasSuffix(".app") else { return nil }
        self.init(String(appFileName.dropFirst(Brave.profileAppNameStart.count).dropLast(".app".count)))
    }

    static func written(in nameFile: URL) -> ProfileName? {
        guard let bytes = FileManager.default.contents(atPath: nameFile.path),
              let text = String(data: bytes.prefix(64), encoding: .utf8) else { return nil }
        return ProfileName(text)
    }

    static func ofLauncher(executable: URL) throws -> ProfileName {
        let nameFile = executable
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/profile-name")
        guard Files.isFile(nameFile) else {
            throw Problem("the launcher has no profile name.")
        }
        guard let name = written(in: nameFile) else {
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
