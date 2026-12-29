import Foundation

struct LogoSource {
    static let largestFile = 20_971_520

    let home: URL
    let search: SiteLogoSearch

    func logo(from input: String) throws -> LogoSearchOutcome {
        let file = file(named: input)
        if Files.isFile(file) { return .found(try logo(inFile: file)) }
        if input.hasPrefix("http://") { throw Problem("only https addresses are used.") }
        if input.hasPrefix("https://") { return try search.outcome(forSiteAt: input) }
        if ["/", ".", "~"].contains(where: input.hasPrefix) { throw Problem("there is no such file.") }
        guard Site.isHostName(String(input.prefix { $0 != "/" })) else {
            throw Problem("that is neither a file nor a website address.")
        }
        return try search.outcome(forSiteAt: "https://" + input)
    }

    private func file(named input: String) -> URL {
        input.hasPrefix("~/") ? home.appendingPathComponent(String(input.dropFirst(2))) : URL(fileURLWithPath: input)
    }

    private func logo(inFile file: URL) throws -> Logo {
        guard let bytes = bytes(of: file), !bytes.isEmpty, bytes.count <= LogoSource.largestFile else {
            throw Problem("that file is empty or larger than 20 MB.")
        }
        guard let picture = PNGPicture(bytes) ?? SVGPicture.drawn(from: bytes) else {
            throw Problem("that file is not an SVG picture or a PNG picture of \(PNGPicture.longestSide) pixels a side at most.")
        }
        guard let png = picture.bytes else {
            throw Problem("that file could not be read as a picture.")
        }
        return Logo(png: png, note: "\(picture.width) x \(picture.height) pixels, from the file \(file.path)")
    }

    private func bytes(of file: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: LogoSource.largestFile + 1)
    }
}
