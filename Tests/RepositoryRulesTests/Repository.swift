import Foundation
import Testing

struct Line {
    let file: String
    let number: Int
    let text: String

    var place: String { "\(file):\(number)" }
    var trimmed: String { text.trimmingCharacters(in: .whitespaces) }
}

enum Repository {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    static let foldersNotScanned: Set<String> = [".git", ".build", ".claude", "dist"]
    static let notText: Set<String> = ["png", "icns", "dmg", "jpg"]

    static func files(under paths: [String]) -> [URL] {
        let found = paths.flatMap { path -> [URL] in
            let url = root.appendingPathComponent(path)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return [] }
            return isFolder.boolValue ? filesInside(url) : [url]
        }
        return found.sorted { $0.path < $1.path }
    }

    static func everyFile() -> [URL] {
        filesInside(root)
    }

    static func name(of file: URL) -> String {
        String(file.path.dropFirst(root.path.count + 1))
    }

    static func lines(of file: URL) -> [Line] {
        guard !notText.contains(file.pathExtension), let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        let shown = name(of: file)
        return text.components(separatedBy: "\n").enumerated().map { Line(file: shown, number: $0.offset + 1, text: $0.element) }
    }

    static func expectNone(_ problems: [String], broken rule: String) {
        #expect(problems.isEmpty, Comment(rawValue: "\(rule)\n" + problems.joined(separator: "\n")))
    }

    private static func filesInside(_ folder: URL) -> [URL] {
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var found: [URL] = []
        for case let url as URL in walk {
            if foldersNotScanned.contains(url.lastPathComponent) {
                walk.skipDescendants()
            } else if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                found.append(url)
            }
        }
        return found
    }
}
