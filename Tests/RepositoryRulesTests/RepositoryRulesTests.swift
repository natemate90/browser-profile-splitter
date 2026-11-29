import Foundation
import Testing

@Suite struct RepositoryRulesTests {
    static let fence = String(repeating: "\u{60}", count: 3)
    static let toolsVersionLine = "// swift-tools-version: 5.9"
    static let oldScriptNamesTheCodeMayName: Set<String> = ["brave-profile-update.sh"]
    static let mailDomainsAllowed: Set<String> = ["users.noreply.github.com", "example.com"]
    static let shellWords = ["/bin/sh", "/bin/bash", "/bin/zsh", "osascript"]
    static let textPlaces = ["Sources", "Tests", "docs", "README.md", "AGENTS.md", "Makefile", "packaging", ".github"]

    private func swiftFiles(under paths: [String]) -> [URL] {
        let files = Repository.files(under: paths).filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        return files
    }

    private func shippedLines() -> [Line] {
        swiftFiles(under: ["Sources"]).flatMap(Repository.lines)
    }

    @Test func noCommentLinesInSwiftFiles() {
        let lines = swiftFiles(under: ["Sources", "Tests"]).flatMap(Repository.lines)
            + Repository.lines(of: Repository.root.appendingPathComponent("Package.swift")).dropFirst()
        let problems = lines.filter { $0.trimmed.hasPrefix("//") || $0.trimmed.hasPrefix("/*") }
            .map { "\($0.place): a comment line. Names and structure carry the meaning. Explanations go in docs/." }
        Repository.expectNone(problems, broken: "No code comments.")
    }

    @Test func packageFileStartsWithTheToolsVersionAndHasNoOtherComment() {
        let first = Repository.lines(of: Repository.root.appendingPathComponent("Package.swift")).first
        #expect(first?.text == RepositoryRulesTests.toolsVersionLine, "Package.swift:1 must be exactly \(RepositoryRulesTests.toolsVersionLine)")
    }

    @Test func noCommentLinesInMakefileAndWorkflows() {
        let files = Repository.files(under: ["Makefile", ".github/workflows"])
        #expect(files.count > 1)
        let problems = files.flatMap(Repository.lines).filter { $0.trimmed.hasPrefix("#") }
            .map { "\($0.place): a comment line." }
        Repository.expectNone(problems, broken: "No comments in the Makefile or in workflows.")
    }

    @Test func noShellIsNamedInShippedCode() {
        var problems: [String] = []
        for line in shippedLines() {
            for word in RepositoryRulesTests.shellWords where line.text.contains(word) {
                problems.append("\(line.place): names \(word)")
            }
            if line.text.contains(#/(^|[^A-Za-z0-9_.])system\(/#) {
                problems.append("\(line.place): calls system(")
            }
            for script in line.text.matches(of: #/[A-Za-z0-9_-]+\.sh\b/#).map({ String($0.output) })
            where !RepositoryRulesTests.oldScriptNamesTheCodeMayName.contains(script) {
                problems.append("\(line.place): names the script \(script)")
            }
        }
        Repository.expectNone(problems, broken: "Nothing is run through a shell, and no script is named except the old ones the code recognises.")
    }

    @Test func noSudoInShippedCode() {
        let problems = shippedLines().filter { $0.text.contains("sudo ") }.map { "\($0.place): names sudo" }
        Repository.expectNone(problems, broken: "No sudo.")
    }

    @Test func noEnvironmentVariableIsReadInShippedCode() {
        let problems = shippedLines().filter { $0.text.contains("environment") || $0.text.contains("getenv") }
            .map { "\($0.place): reads the environment" }
        Repository.expectNone(problems, broken: "No test switches or environment overrides in shipped code.")
    }

    @Test func noHomePathInAnyTextFile() {
        let problems = textLines().filter { $0.text.contains(#/\/Users\//#) }.map { "\($0.place): holds a home path" }
        Repository.expectNone(problems, broken: "Nothing private in the repository.")
    }

    @Test func noPrivateNetworkAddressInAnyTextFile() {
        let address = #/(^|[^0-9.])(192\.168|10\.[0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}($|[^0-9])/#
        let problems = textLines().filter { $0.text.contains(address) }.map { "\($0.place): holds a private network address" }
        Repository.expectNone(problems, broken: "Nothing private in the repository.")
    }

    @Test func noEmailAddressExceptAGitHubNoReplyOneInAnyTextFile() {
        let mail = #/[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+)/#
        var problems: [String] = []
        for line in textLines() {
            for found in line.text.matches(of: mail) {
                let domain = String(found.output.1)
                let isForExamples = RepositoryRulesTests.mailDomainsAllowed.contains(domain) || domain.hasSuffix(".example")
                if !isForExamples { problems.append("\(line.place): holds the address \(found.output.0)") }
            }
        }
        Repository.expectNone(problems, broken: "Only a GitHub no-reply address may appear. example.com and .example are reserved for examples.")
    }

    @Test func noShellScriptFileExistsAnywhere() {
        let problems = Repository.everyFile().filter { $0.pathExtension == "sh" }.map { "\(Repository.name(of: $0)): a shell script" }
        Repository.expectNone(problems, broken: "No shell scripts in the product.")
    }

    @Test func everyRelativeLinkInTheReadmeAndDocsPointsAtAFileThatExists() {
        let problems = pages().flatMap { page in links(in: page).compactMap { problem(with: $0) } }
        Repository.expectNone(problems, broken: "Every relative link and image must point at a file that exists.")
    }

    @Test func everyAnchorInTheReadmeAndDocsMatchesAHeading() {
        let problems = pages().flatMap { page in links(in: page).compactMap { anchorProblem(with: $0) } }
        Repository.expectNone(problems, broken: "Every #anchor must match a heading of the page it points at.")
    }

    private func textLines() -> [Line] {
        let files = Repository.files(under: RepositoryRulesTests.textPlaces)
        #expect(files.count > 50)
        return files.flatMap(Repository.lines)
    }

    private func pages() -> [URL] {
        let docs = Repository.files(under: ["docs"]).filter { $0.pathExtension == "md" }
        #expect(!docs.isEmpty)
        return Repository.files(under: ["README.md"]) + docs
    }

    private struct Link {
        let line: Line
        let page: URL
        let target: String
    }

    private func links(in page: URL) -> [Link] {
        var inFence = false
        var found: [Link] = []
        for line in Repository.lines(of: page) {
            if line.trimmed.hasPrefix(RepositoryRulesTests.fence) {
                inFence.toggle()
                continue
            }
            guard !inFence else { continue }
            let targets = line.text.matches(of: #/\]\(([^)\s]+)\)/#).map { String($0.output.1) }
                + line.text.matches(of: #/(?:src|href)="([^"]+)"/#).map { String($0.output.1) }
            for target in targets where !target.contains(":") {
                found.append(Link(line: line, page: page, target: target))
            }
        }
        return found
    }

    private func destination(of link: Link) -> (file: URL, anchor: String?) {
        let parts = link.target.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let path = (String(parts[0]).removingPercentEncoding ?? String(parts[0]))
        let file = path.isEmpty ? link.page : link.page.deletingLastPathComponent().appendingPathComponent(path).standardized
        return (file, parts.count > 1 ? String(parts[1]) : nil)
    }

    private func problem(with link: Link) -> String? {
        let file = destination(of: link).file
        return FileManager.default.fileExists(atPath: file.path) ? nil : "\(link.line.place): \(link.target) points at nothing"
    }

    private func anchorProblem(with link: Link) -> String? {
        let (file, anchor) = destination(of: link)
        guard let anchor, !anchor.isEmpty, FileManager.default.fileExists(atPath: file.path) else { return nil }
        return headingAnchors(in: file).contains(anchor) ? nil : "\(link.line.place): \(link.target) matches no heading in \(Repository.name(of: file))"
    }

    private func headingAnchors(in page: URL) -> Set<String> {
        var inFence = false
        var anchors: Set<String> = []
        for line in Repository.lines(of: page) {
            if line.trimmed.hasPrefix(RepositoryRulesTests.fence) {
                inFence.toggle()
            } else if !inFence, line.text.hasPrefix("#"), let heading = line.text.firstMatch(of: #/^#+\s+(.*)$/#) {
                anchors.insert(anchor(forHeading: String(heading.output.1)))
            }
        }
        return anchors
    }

    private func anchor(forHeading heading: String) -> String {
        let kept = heading.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
        return kept.replacingOccurrences(of: " ", with: "-")
    }
}
