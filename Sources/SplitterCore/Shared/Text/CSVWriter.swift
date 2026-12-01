import Foundation

enum CSVWriter {
    private static let charactersToQuote = CharacterSet(charactersIn: ",;\"\r\n")

    static func text(of rows: [[String]]) -> String {
        rows.map { $0.map(cell).joined(separator: ",") + "\r\n" }.joined()
    }

    private static func cell(_ text: String) -> String {
        guard text.rangeOfCharacter(from: charactersToQuote) != nil else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
