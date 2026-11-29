import Foundation

enum LinkTags {
    private static let opening = Array("<link".utf8)
    private static let closing = UInt8(ascii: ">")
    private static let charactersAfterTheTagName = Array(" \t\n\r\u{0C}/>".utf8)

    static func attributes(ofEachTagIn page: String) -> [[String: String]] {
        let bytes = Array(page.utf8)
        var tags: [[String: String]] = []
        var position = 0
        while position < bytes.count {
            guard startsALinkTag(bytes, at: position) else {
                position += 1
                continue
            }
            let inside = bytes[(position + opening.count)...].prefix { $0 != closing }
            tags.append(TagAttributes.read(from: String(decoding: inside, as: UTF8.self)))
            position = inside.endIndex
        }
        return tags
    }

    private static func startsALinkTag(_ bytes: [UInt8], at start: Int) -> Bool {
        let end = start + opening.count
        guard bytes[start] == opening[0], end < bytes.count, charactersAfterTheTagName.contains(bytes[end]) else {
            return false
        }
        return (1..<opening.count).allSatisfy { bytes[start + $0] | 0x20 == opening[$0] }
    }
}

struct TagAttributes {
    private var rest: Substring

    static func read(from insideOfTag: String) -> [String: String] {
        var reader = TagAttributes(rest: Substring(insideOfTag))
        var found: [String: String] = [:]
        while let attribute = reader.next() {
            if found[attribute.name] == nil { found[attribute.name] = attribute.value }
        }
        return found
    }

    private mutating func next() -> (name: String, value: String)? {
        rest = rest.drop(while: TagAttributes.separatesAttributes)
        guard !rest.isEmpty else { return nil }
        let name = take(while: { !TagAttributes.separatesAttributes($0) }).lowercased()
        rest = rest.drop(while: \.isWhitespace)
        guard rest.first == "=" else { return (name, "") }
        rest = rest.dropFirst().drop(while: \.isWhitespace)
        return (name, value().replacingOccurrences(of: "&amp;", with: "&"))
    }

    private mutating func value() -> String {
        guard let quote = rest.first, quote == "\"" || quote == "'" else {
            return take(while: { !$0.isWhitespace })
        }
        rest = rest.dropFirst()
        let quoted = take(while: { $0 != quote })
        rest = rest.dropFirst()
        return quoted
    }

    private mutating func take(while belongs: (Character) -> Bool) -> String {
        let taken = rest.prefix(while: belongs)
        rest = rest[taken.endIndex...]
        return String(taken)
    }

    private static func separatesAttributes(_ character: Character) -> Bool {
        character.isWhitespace || character == "/" || character == "="
    }
}
