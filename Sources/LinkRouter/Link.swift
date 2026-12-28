import Foundation
import SplitterCore

struct Link {
    let text: String
    let summary: String
    let site: ClickedSite?
    var rule = RuleMatch.none
    var ruledSite: SitePattern?

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 65536,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased() else { return nil }
        let full = url.absoluteString
        guard !full.unicodeScalars.contains(where: { $0.value < 0x21 || $0.value == 0x7F }) else {
            return nil
        }
        switch scheme {
        case "http", "https":
            guard let host = url.host, !host.isEmpty else { return nil }
            summary = scheme + "://" + Link.safe(host, limit: 253)
        case "file":
            guard url.path.hasPrefix("/") else { return nil }
            summary = "file://"
        default:
            return nil
        }
        text = full
        site = ClickedSite(url)
    }

    static func safe(_ value: String, limit: Int) -> String {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_:[]+")
        let kept = value.unicodeScalars.filter { allowed.contains($0) }.prefix(limit)
        return String(String.UnicodeScalarView(kept))
    }

    static func schemeOnly(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let colon = trimmed.firstIndex(of: ":") else { return "none" }
        let scheme = String(trimmed[..<colon])
        let isScheme = scheme.range(of: "^[A-Za-z][A-Za-z0-9+.-]{0,19}$", options: .regularExpression) != nil
        return isScheme ? scheme.lowercased() : "none"
    }
}
