import Foundation

struct SiteAddress: Equatable {
    let text: String
    let host: String
    let port: String
    let path: String

    init?(_ text: String) {
        let shape = #/https://([A-Za-z0-9.-]{1,253})(:[0-9]{1,5})?(/[A-Za-z0-9._~%/?=&+,:@!-]*)?/#
        guard let parts = text.wholeMatch(of: shape) else { return nil }
        self.text = text
        host = String(parts.1)
        port = String(parts.2 ?? "")
        path = String(parts.3 ?? "")
    }

    var origin: String { "https://\(host)\(port)" }
    var url: URL? { URL(string: text) }
}
