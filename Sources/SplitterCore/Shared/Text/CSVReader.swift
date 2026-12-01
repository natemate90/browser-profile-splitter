struct CSVReader {
    private static let quote: Unicode.Scalar = "\""
    private static let byteOrderMark: Unicode.Scalar = "\u{FEFF}"

    private let separator: Unicode.Scalar
    private var rest: Substring.UnicodeScalarView

    init(_ text: String, separator: Unicode.Scalar = ",") {
        self.separator = separator
        rest = text[...].unicodeScalars
        _ = take(CSVReader.byteOrderMark)
    }

    var isAtEnd: Bool { rest.isEmpty }

    mutating func nextRow() throws -> [String] {
        var row: [String] = []
        repeat {
            row.append(try take(CSVReader.quote) ? quotedCell() : plainCell())
        } while take(separator)
        guard takeLineEnd() || isAtEnd else { throw CSVReader.badQuotes }
        return row
    }

    private static var badQuotes: Problem {
        Problem("its quotation marks are not valid.")
    }

    private mutating func plainCell() -> String {
        takeText(upTo: [separator, CSVReader.quote, "\r", "\n"])
    }

    private mutating func quotedCell() throws -> String {
        var parts: [String] = []
        repeat {
            parts.append(takeText(upTo: [CSVReader.quote]))
            guard take(CSVReader.quote) else { throw CSVReader.badQuotes }
        } while take(CSVReader.quote)
        return parts.joined(separator: "\"")
    }

    private mutating func takeText(upTo ends: [Unicode.Scalar]) -> String {
        let text = rest.prefix { !ends.contains($0) }
        rest = rest[text.endIndex...]
        return String(text)
    }

    private mutating func takeLineEnd() -> Bool {
        let hasReturn = take("\r")
        return take("\n") || hasReturn
    }

    private mutating func take(_ wanted: Unicode.Scalar) -> Bool {
        guard rest.first == wanted else { return false }
        rest = rest.dropFirst()
        return true
    }
}
