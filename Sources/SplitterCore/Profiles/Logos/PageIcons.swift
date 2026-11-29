import Foundation

struct PageIcons {
    static let mostLinks = 40
    static let smallestSide = 128
    static let usualTouchIconSide = 180
    static let touchIconNames = ["apple-touch-icon", "apple-touch-icon-precomposed"]

    let site: Site

    func candidates(inPage page: String, at address: SiteAddress) -> [IconCandidate] {
        let links = LinkTags.attributes(ofEachTagIn: page).filter { $0["href"] != nil && relation(of: $0).contains("icon") }
        return links.prefix(PageIcons.mostLinks).compactMap { link in
            guard let side = side(ofPageIcon: link),
                  let target = site.address(of: link["href"] ?? "", foundAt: address) else { return nil }
            return IconCandidate(declaredSide: side, address: target)
        }
    }

    func manifestAddress(inPage page: String, at address: SiteAddress) -> SiteAddress? {
        let link = LinkTags.attributes(ofEachTagIn: page).first { $0["href"] != nil && relation(of: $0) == "manifest" }
        return link.flatMap { site.address(of: $0["href"] ?? "", foundAt: address) }
    }

    func candidates(inManifest bytes: Data, at address: SiteAddress) -> [IconCandidate] {
        let manifest = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any]
        let icons = (manifest?["icons"] as? [Any] ?? []).prefix(PageIcons.mostLinks).compactMap { $0 as? [String: Any] }
        return icons.compactMap { icon in
            let side = PageIcons.declaredSide(icon["sizes"] as? String ?? "")
            guard side >= PageIcons.smallestSide,
                  let target = site.address(of: icon["src"] as? String ?? "", foundAt: address) else { return nil }
            return IconCandidate(declaredSide: side, address: target)
        }
    }

    static func declaredSide(_ sizes: String) -> Int {
        let sides = sizes.split(whereSeparator: \.isWhitespace).compactMap { size -> Int? in
            guard let parts = size.wholeMatch(of: #/([0-9]{1,4})[xX]([0-9]{1,4})/#), parts.1 == parts.2 else { return nil }
            return Int(parts.1)
        }
        return sides.max() ?? 0
    }

    private func relation(of link: [String: String]) -> String {
        (link["rel"] ?? "").lowercased()
    }

    private func side(ofPageIcon link: [String: String]) -> Int? {
        let kinds = relation(of: link).split(separator: " ").map(String.init)
        let declared = PageIcons.declaredSide(link["sizes"] ?? "")
        if kinds.contains(where: PageIcons.touchIconNames.contains) {
            return declared > 0 ? declared : PageIcons.usualTouchIconSide
        }
        return kinds.contains("icon") && declared >= PageIcons.smallestSide ? declared : nil
    }
}
