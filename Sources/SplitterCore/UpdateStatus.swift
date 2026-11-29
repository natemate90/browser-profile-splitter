import Foundation

struct UpdateStatus {
    let result: String
    let error: String
    let lastSuccessText: String
    let lastCheck: Int
    let lastSuccess: Int

    init(text: String) {
        let lines = text.split(separator: "\n").map(String.init)
        func value(_ key: String) -> String {
            let line = lines.first { $0.hasPrefix(key + "=") } ?? ""
            return PrintableText.cleaned(String(line.dropFirst(key.count + 1)))
        }
        result = value("last_result")
        error = value("last_error")
        lastSuccessText = value("last_success")
        lastCheck = SecondsText.value(value("last_check_epoch"))
        lastSuccess = SecondsText.value(value("last_success_epoch"))
    }

    static func read(from file: URL) -> UpdateStatus {
        let bytes = FileManager.default.contents(atPath: file.path) ?? Data()
        return UpdateStatus(text: String(decoding: bytes.prefix(65536), as: UTF8.self))
    }
}

enum PrintableText {
    static let longestLength = 300

    static func cleaned(_ value: String) -> String {
        let printable = value.unicodeScalars.filter { (0x20...0x7E).contains($0.value) }
        return String(String.UnicodeScalarView(printable.prefix(longestLength)))
    }
}

enum SecondsText {
    static func value(_ text: String) -> Int {
        let isShortNumber = (1...12).contains(text.count) && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
        return isShortNumber ? Int(text) ?? 0 : 0
    }
}
