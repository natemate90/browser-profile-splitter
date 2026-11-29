import Foundation

struct UpdateStatus {
    enum Result: String {
        case ok
        case failed
        case network
    }

    private enum Key: String, CaseIterable {
        case lastCheck = "last_check"
        case lastCheckSeconds = "last_check_epoch"
        case result = "last_result"
        case message = "last_message"
        case lastSuccess = "last_success"
        case lastSuccessSeconds = "last_success_epoch"
        case error = "last_error"
        case errorTime = "last_error_time"
        case latestVersion = "latest_version"
        case masterVersion = "master_version"
    }

    private var values: [Key: String] = [:]

    init(text: String) {
        let lines = text.split(separator: "\n").map(String.init)
        for key in Key.allCases {
            let line = lines.first { $0.hasPrefix(key.rawValue + "=") } ?? ""
            values[key] = PrintableText.cleaned(String(line.dropFirst(key.rawValue.count + 1)))
        }
    }

    static func read(from file: URL) -> UpdateStatus {
        let bytes = FileManager.default.contents(atPath: file.path) ?? Data()
        return UpdateStatus(text: String(decoding: bytes.prefix(65536), as: UTF8.self))
    }

    var result: Result? { Result(rawValue: self[.result]) }
    var message: String { self[.message] }
    var error: String { self[.error] }
    var lastSuccessText: String { self[.lastSuccess] }
    var lastCheck: Int { SecondsText.value(self[.lastCheckSeconds]) }
    var lastSuccess: Int { SecondsText.value(self[.lastSuccessSeconds]) }

    var text: String {
        Key.allCases.map { "\($0.rawValue)=\(self[$0])\n" }.joined()
    }

    func recording(_ result: Result, _ message: String, at time: Date, latestVersion: String,
                   masterVersion: String) -> UpdateStatus {
        var status = self
        let readableTime = Timestamp.readable(time)
        let seconds = String(Timestamp.wholeSeconds(time))
        status.values[.lastCheck] = readableTime
        status.values[.lastCheckSeconds] = seconds
        status.values[.result] = result.rawValue
        status.values[.message] = PrintableText.cleaned(message)
        status.values[.lastSuccess] = result == .ok ? readableTime : lastSuccessText
        status.values[.lastSuccessSeconds] = result == .ok ? seconds : (lastSuccess > 0 ? String(lastSuccess) : "")
        status.values[.error] = result == .ok ? error : PrintableText.cleaned(message)
        status.values[.errorTime] = result == .ok ? self[.errorTime] : readableTime
        status.values[.latestVersion] = PrintableText.cleaned(latestVersion)
        status.values[.masterVersion] = PrintableText.cleaned(masterVersion)
        return status
    }

    func replace(_ file: URL) -> Bool {
        let draft = file.appendingPathExtension(String(ProcessInfo.processInfo.processIdentifier))
        let isReplaced = (try? Data(text.utf8).write(to: draft)) != nil && rename(draft.path, file.path) == 0
        if !isReplaced {
            try? FileManager.default.removeItem(at: draft)
        }
        return isReplaced
    }

    private subscript(key: Key) -> String {
        values[key] ?? ""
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
