import Foundation

enum PrintableText {
    static let longestLength = 300

    static func cleaned(_ value: String) -> String {
        let printable = value.unicodeScalars.filter { (0x20...0x7E).contains($0.value) }
        return String(String.UnicodeScalarView(printable.prefix(longestLength)))
    }
}
