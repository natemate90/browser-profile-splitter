import Foundation

struct AppcastDownload {
    private let attributes: [String: String]

    init(attributes: [String: String]) {
        self.attributes = attributes
    }

    var address: String? { attributes["url"] }
    var size: String? { attributes["length"] }
    var build: String? { onlyValue(named: "version") }
    var shortVersion: String? { onlyValue(named: "shortVersionString") }

    private func onlyValue(named name: String) -> String? {
        let values = attributes.filter { $0.key.split(separator: ":").last.map(String.init) == name }.values
        return values.count == 1 ? values.first : nil
    }
}

final class Appcast: NSObject, XMLParserDelegate {
    static let placeOfDownloads = ["rss", "channel", "item", "enclosure"]

    private var place: [String] = []
    private var downloads: [AppcastDownload] = []

    static func downloads(in feed: Data) -> [AppcastDownload] {
        let appcast = Appcast()
        let parser = XMLParser(data: feed)
        parser.delegate = appcast
        parser.shouldResolveExternalEntities = false
        return parser.parse() ? appcast.downloads : []
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        place.append(elementName)
        if place == Appcast.placeOfDownloads {
            downloads.append(AppcastDownload(attributes: attributes))
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        place.removeLast()
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }
}
