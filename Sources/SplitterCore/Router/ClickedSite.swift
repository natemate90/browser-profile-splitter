import Foundation

public struct ClickedSite {
    static let mostExtraDecodings = 8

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
            guard let name = String(part).removingPercentEncoding else { return nil }
            if name == "." { continue }
            if name == ".." {
                _ = names.popLast()
                continue
            }
            guard isSafeHoweverOftenDecoded(name) else { return nil }
            names.append(name)
        }
        return names
    }

    private static func isSafeHoweverOftenDecoded(_ name: String) -> Bool {
        var bytes = Array(name.utf8)
        guard !hidesADotStep(bytes) else { return false }
        for _ in 1...mostExtraDecodings {
            let decoded = decodedOnce(bytes)
            if decoded == bytes { return true }
            guard !hidesADotStep(decoded), !decoded.contains(where: isSlashOrBackslash) else { return false }
            bytes = decoded
        }
        return false
    }

    private static func decodedOnce(_ bytes: [UInt8]) -> [UInt8] {
        var decoded: [UInt8] = []
        var rest = bytes[...]
        while let byte = rest.popFirst() {
            if byte == UInt8(ascii: "%"), let value = hexPair(rest.prefix(2)) {
                decoded.append(value)
                rest = rest.dropFirst(2)
            } else {
                decoded.append(byte)
            }
        }
        return decoded
    }

    private static func hexPair(_ bytes: ArraySlice<UInt8>) -> UInt8? {
        guard bytes.count == 2, bytes.allSatisfy({ Character(UnicodeScalar($0)).isHexDigit }) else { return nil }
        return UInt8(String(decoding: bytes, as: UTF8.self), radix: 16)
    }

    private static func hidesADotStep(_ bytes: [UInt8]) -> Bool {
        let parts = bytes.split { isSlashOrBackslash($0) || $0 == UInt8(ascii: ";") }
        return parts.contains { $0.count <= 2 && $0.allSatisfy { $0 == UInt8(ascii: ".") } }
    }

    private static func isSlashOrBackslash(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: "/") || byte == UInt8(ascii: "\\")
    }
}
