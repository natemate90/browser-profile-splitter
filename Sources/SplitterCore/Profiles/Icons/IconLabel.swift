import Foundation

public struct IconLabel: Equatable {
    public static let longestLength = 12
    public static let rule = "label may only hold letters, digits, spaces and dashes, 12 characters at most."

    public let text: String

    public init?(_ text: String) {
        guard ProfileName.isPlainWording(text, atMost: IconLabel.longestLength) else { return nil }
        self.text = text
    }

    public init(startOf profile: ProfileName) {
        var start = profile.text.prefix(IconLabel.longestLength)
        while start.last == " " || start.last == "-" { start.removeLast() }
        text = String(start)
    }

    static func stored(in file: URL) -> IconLabel? {
        guard Files.isFileNotLink(file) else { return nil }
        return Files.firstLine(of: file).flatMap { IconLabel($0) }
    }

    func store(in file: URL) throws {
        try Files.replace(file, with: Data((text + "\n").utf8))
    }
}
