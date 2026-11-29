import Foundation

enum SecondsText {
    static func value(_ text: String) -> Int {
        let isShortNumber = (1...12).contains(text.count) && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
        return isShortNumber ? Int(text) ?? 0 : 0
    }
}
