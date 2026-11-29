import Foundation

enum PlainText {
    static func sentence(_ error: Error) -> String {
        sentence(error.localizedDescription)
    }

    static let wordsThatStartSmall = ["macOS", "psplit"]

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
}
