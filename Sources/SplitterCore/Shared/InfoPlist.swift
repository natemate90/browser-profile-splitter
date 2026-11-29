import Foundation

enum InfoPlist {
    static func file(ofApp app: URL) -> URL {
        app.appendingPathComponent("Contents/Info.plist")
    }

    static func text(_ key: String, ofApp app: URL) -> String? {
        guard let bytes = FileManager.default.contents(atPath: file(ofApp: app).path),
              let content = try? PropertyListSerialization.propertyList(from: bytes, format: nil),
              let facts = content as? [String: Any] else { return nil }
        return facts[key] as? String
    }
}
