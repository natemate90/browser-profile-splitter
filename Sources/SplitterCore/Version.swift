import Foundation

struct Version: Comparable, CustomStringConvertible {
    let description: String
    private let numbers: [NumberOfAnyLength]

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap(NumberOfAnyLength.init)
        guard numbers.count == parts.count else { return nil }
        self.description = text
        self.numbers = numbers
    }

    static func ofApp(at app: URL) -> Version? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let bytes = FileManager.default.contents(atPath: plist.path),
              let content = try? PropertyListSerialization.propertyList(from: bytes, format: nil),
              let facts = content as? [String: Any],
              let text = facts["CFBundleShortVersionString"] as? String else { return nil }
        return Version(text)
    }

    static func isNewer(_ candidate: Version?, than current: Version?) -> Bool {
        guard let candidate, let current else { return false }
        return candidate > current
    }

    static func < (left: Version, right: Version) -> Bool {
        let length = max(left.numbers.count, right.numbers.count)
        return left.numbers(paddedTo: length).lexicographicallyPrecedes(right.numbers(paddedTo: length))
    }

    static func == (left: Version, right: Version) -> Bool {
        let length = max(left.numbers.count, right.numbers.count)
        return left.numbers(paddedTo: length) == right.numbers(paddedTo: length)
    }

    private func numbers(paddedTo length: Int) -> [NumberOfAnyLength] {
        numbers + Array(repeating: .zero, count: length - numbers.count)
    }
}

struct NumberOfAnyLength: Comparable {
    static let zero = NumberOfAnyLength(digitsWithoutLeadingZeros: "0")

    private let digitsWithoutLeadingZeros: String

    private init(digitsWithoutLeadingZeros: String) {
        self.digitsWithoutLeadingZeros = digitsWithoutLeadingZeros
    }

    init?(_ text: Substring) {
        guard !text.isEmpty, text.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }
        let significant = text.drop { $0 == "0" }
        digitsWithoutLeadingZeros = significant.isEmpty ? "0" : String(significant)
    }

    static func < (left: NumberOfAnyLength, right: NumberOfAnyLength) -> Bool {
        let ours = left.digitsWithoutLeadingZeros
        let theirs = right.digitsWithoutLeadingZeros
        let hasFewerDigits = ours.count < theirs.count
        let hasAsManyDigits = ours.count == theirs.count
        return hasFewerDigits || (hasAsManyDigits && ours < theirs)
    }
}
