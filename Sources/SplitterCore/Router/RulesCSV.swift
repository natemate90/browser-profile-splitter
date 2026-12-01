import Foundation

enum RulesCSV {
    static let largestFile = RouterSettings.largestRulesFile

    static func text(of rules: [SiteRule]) -> String {
        CSVWriter.text(of: rules.map { [$0.site.text] + $0.profiles.map(\.text) })
    }

    static func rules(inFile file: URL) throws -> [SiteRule] {
        guard Files.isFileNotLink(file), let size = Files.size(of: file) else {
            throw Problem("the CSV file cannot be read.")
        }
        guard size <= largestFile else { throw Problem("the CSV file is larger than 1 MB.") }
        guard let text = SmallTextFile.text(of: file, atMost: largestFile) else {
            throw Problem("the CSV file cannot be read as UTF-8 text.")
        }
        return try rules(in: text)
    }

    static func rules(in text: String) throws -> [SiteRule] {
        var reader = CSVReader(text, separator: separator(in: text))
        var rules: [SiteRule] = []
        var number = 0
        while !reader.isAtEnd {
            number += 1
            do {
                if let rule = try rule(in: reader.nextRow()) { rules.append(rule) }
            } catch {
                throw Problem("row \(number) has a problem, so no rules were added: \(error.localizedDescription)")
            }
        }
        guard !rules.isEmpty else { throw Problem("the CSV file holds no rules.") }
        return rules
    }

    private static func separator(in text: String) -> Unicode.Scalar {
        let lastOfEachLine = text.unicodeScalars.split { $0 == "\r" || $0 == "\n" }
            .compactMap { line in line.last { $0 == "," || $0 == ";" } }
        let semicolons = lastOfEachLine.filter { $0 == ";" }.count
        return semicolons > lastOfEachLine.count - semicolons ? ";" : ","
    }

    private static func rule(in row: [String]) throws -> SiteRule? {
        guard let last = row.lastIndex(where: { !$0.isEmpty }) else { return nil }
        let site = try SitePattern(row[0])
        let rule = try SiteRule(site: site, profiles: row[...last].dropFirst().map(profile))
        try RouterSettings.checkThatItReadsBack(rule)
        return rule
    }

    private static func profile(in cell: String) throws -> ProfileName {
        guard !cell.isEmpty else { throw Problem("there is an empty cell before a profile.") }
        guard let profile = ProfileName(cell) else { throw Problem("a profile \(ProfileName.rule)") }
        return profile
    }
}
