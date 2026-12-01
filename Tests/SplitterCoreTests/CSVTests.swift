import Foundation
import Testing
@testable import SplitterCore

@Suite struct CSVTests {
    private func rows(_ text: String, separator: Unicode.Scalar = ",") throws -> [[String]] {
        var reader = CSVReader(text, separator: separator)
        var rows: [[String]] = []
        while !reader.isAtEnd { rows.append(try reader.nextRow()) }
        return rows
    }

    @Test(arguments: ["a,b\nc\n", "a,b\r\nc\r\n", "a,b\rc\r", "a,b\r\nc", "\u{FEFF}a,b\nc", "\"a\",\"b\"\r\n\"c\"",
                      "\u{FEFF}\"a\",b\nc"])
    func everyLineEndingAndAByteOrderMarkGiveTheSameRows(_ text: String) throws {
        #expect(try rows(text) == [["a", "b"], ["c"]])
    }

    @Test func quotedCellsMayHoldSeparatorsQuotesAndLineBreaks() throws {
        #expect(try rows("\"a,b\",\"c\"\"d\"\"\",\"e\r\nf\",\"\"\ng") == [["a,b", "c\"d\"", "e\r\nf", ""], ["g"]])
        #expect(try rows("a,b;\"c;d\"", separator: ";") == [["a,b", "c;d"]])
    }

    @Test func emptyCellsAndEmptyRowsAreKept() throws {
        #expect(try rows("") == [])
        #expect(try rows(",a,\n\n,") == [["", "a", ""], [""], ["", ""]])
    }

    @Test func anAccentAfterASeparatorOrAQuoteDoesNotHideIt() throws {
        #expect(try rows("a,\u{301}b") == [["a", "\u{301}b"]])
        #expect(throws: (any Error).self) { try rows("\"a\"\u{301},b") }
    }

    @Test(arguments: ["\"a", "\"a\"\"", "\"a\"b", "a\"b", "a\"b\"", " \"a\"", "a,\"b\nc", "\"a\" ,b"])
    func quotesThatAreNotValidAreRefused(_ text: String) {
        #expect(throws: (any Error).self) { try rows(text) }
    }

    @Test func theWriterQuotesOnlyWhatNeedsItAndTheReaderGivesTheSameRows() throws {
        let cells = [["a", "b c"], ["a,b", "c\"d", "e\r\nf", "g\nh", "i;j"], ["", "k", " l "]]
        let text = CSVWriter.text(of: cells)
        #expect(text == "a,b c\r\n\"a,b\",\"c\"\"d\",\"e\r\nf\",\"g\nh\",\"i;j\"\r\n,k, l \r\n")
        #expect(try rows(text) == cells)
    }
}
