import Foundation

struct SiteLogoSearch {
    static let largestPage = 5_242_880
    static let largestManifest = 262_144
    static let largestIcon = 3_145_728
    static let mostIconsFetched = 8
    static let usualIconPath = "/apple-touch-icon.png"

    let fetcher: SiteFetcher
    let output: Output

    func outcome(forSiteAt text: String) throws -> LogoSearchOutcome {
        guard let typed = SiteAddress(text), let site = Site(startingAt: typed),
              let start = SiteAddress(typed.path.isEmpty ? text + "/" : text) else {
            throw Problem("that is not a plain https address.")
        }
        output.line("Looking for an icon on \(site.root).")
        let visit = SiteVisit(to: site, with: fetcher)
        let best = largestSquarePicture(among: candidates(startingAt: start, during: visit), during: visit)
        if visit.wasStopped { throw StopRequested() }
        guard visit.answersReceived > 0 else {
            throw Problem("\(site.root) gave no answer that could be read.")
        }
        guard let best, let png = best.picture.bytes else {
            let smallest = PageIcons.smallestSide
            return .nothingSuitable(reason: "no square PNG icon of at least \(smallest) pixels was found on \(site.root).")
        }
        let side = best.picture.width
        output.line("Found an icon of \(side) x \(side) pixels.")
        output.line("A company's logo belongs to that company. Check that you may use it.")
        return .found(Logo(png: png, note: "\(side) x \(side) pixels, fetched from \(best.address.text)"))
    }

    private func candidates(startingAt start: SiteAddress, during visit: SiteVisit) -> [IconCandidate] {
        guard let page = visit.answer(from: start, atMost: SiteLogoSearch.largestPage) else {
            output.line("The page could not be read. Trying the usual icon address.")
            return usualIcon(on: visit.site, nextTo: start)
        }
        let icons = PageIcons(site: visit.site)
        let text = String(decoding: page.bytes, as: UTF8.self)
        let named = icons.candidates(inPage: text, at: page.address)
        let inManifest = manifestCandidates(in: text, of: page, using: icons, during: visit)
        return withoutRepeats(named + inManifest + usualIcon(on: visit.site, nextTo: page.address))
    }

    private func manifestCandidates(in text: String, of page: SiteAnswer, using icons: PageIcons,
                                    during visit: SiteVisit) -> [IconCandidate] {
        guard let address = icons.manifestAddress(inPage: text, at: page.address),
              let manifest = visit.answer(from: address, atMost: SiteLogoSearch.largestManifest) else { return [] }
        return icons.candidates(inManifest: manifest.bytes, at: manifest.address)
    }

    private func usualIcon(on site: Site, nextTo page: SiteAddress) -> [IconCandidate] {
        let address = site.address(page.origin + SiteLogoSearch.usualIconPath)
        return address.map { [IconCandidate(declaredSide: 0, address: $0)] } ?? []
    }

    private func withoutRepeats(_ candidates: [IconCandidate]) -> [IconCandidate] {
        var kept: [IconCandidate] = []
        for candidate in candidates where !kept.contains(where: { $0.address == candidate.address }) {
            kept.append(candidate)
        }
        return kept
    }

    private func largestSquarePicture(among candidates: [IconCandidate],
                                      during visit: SiteVisit) -> (picture: PNGPicture, address: SiteAddress)? {
        var best: (picture: PNGPicture, address: SiteAddress)?
        for candidate in largestDeclaredFirst(candidates).prefix(SiteLogoSearch.mostIconsFetched) {
            guard let answer = visit.answer(from: candidate.address, atMost: SiteLogoSearch.largestIcon),
                  let picture = PNGPicture(answer.bytes), picture.isSquare,
                  picture.width >= PageIcons.smallestSide, picture.width > best?.picture.width ?? 0 else { continue }
            best = (picture, answer.address)
        }
        return best
    }

    private func largestDeclaredFirst(_ candidates: [IconCandidate]) -> [IconCandidate] {
        candidates.enumerated().sorted { left, right in
            left.element.declaredSide != right.element.declaredSide
                ? left.element.declaredSide > right.element.declaredSide
                : left.offset < right.offset
        }.map(\.element)
    }
}
