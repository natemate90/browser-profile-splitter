import Foundation
import SplitterCore

enum PlainText {
    static let wordsThatStartSmall = ["macOS", "psplit"]

    static func sentence(_ error: Error) -> String {
        sentence(error.localizedDescription)
    }

    static func sentence(_ text: String) -> String {
        guard !wordsThatStartSmall.contains(where: text.hasPrefix) else { return text }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func path(_ place: URL) -> String {
        (place.path as NSString).abbreviatingWithTildeInPath
    }

    static func size(_ bytes: Int64?) -> String {
        bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "size unknown"
    }

    static func brave(_ appVersion: String) -> String {
        "Brave \(Brave.shortVersion(ofAppVersion: appVersion))"
    }

    static func version(_ appVersion: String, of browser: Browser) -> String {
        browser == .brave ? brave(appVersion) : "\(browser.name) \(appVersion)"
    }

    static func counted(_ count: Int, _ one: String, _ many: String) -> String {
        "\(count) \(count == 1 ? one : many)"
    }
}
