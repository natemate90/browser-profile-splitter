import Foundation

public struct ClickedSite {
    let host: String
    let path: [String]?

    public init?(_ address: URL) {
        guard ["http", "https"].contains(address.scheme?.lowercased()), !address.absoluteString.contains("\\"),
              let host = address.host(percentEncoded: true),
              host.wholeMatch(of: #/[A-Za-z0-9._-]+/#) != nil else { return nil }
        self.host = ClickedSite.comparable(host)
        path = ClickedSite.resolved(address.path(percentEncoded: true))
    }

    static func comparable(_ host: String) -> String {
        let lowercased = host.lowercased()
        return lowercased.hasSuffix(".") ? String(lowercased.dropLast()) : lowercased
    }

    static func resolved(_ path: String) -> [String]? {
        var names: [String] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: false).dropFirst() {
            guard let name = String(part).removingPercentEncoding, !name.contains("%") else { return nil }
            if name == "." { continue }
            if name == ".." {
                _ = names.popLast()
                continue
            }
            guard !hidesADotStep(name) else { return nil }
            names.append(name)
        }
        return names
    }

    private static func hidesADotStep(_ name: String) -> Bool {
        name.split { "/\\;".contains($0) }.contains { $0 == "." || $0 == ".." }
    }
}
