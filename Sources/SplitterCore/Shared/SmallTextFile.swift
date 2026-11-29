import Foundation

public enum SmallTextFile {
    public static let largestSize = 4096
    static let folderPermissions = 0o700
    static let filePermissions = 0o600

    public static func firstLine(of file: URL) -> String? {
        guard let text = text(of: file) else { return nil }
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func lines(of file: URL) -> [String] {
        guard let text = text(of: file) else { return [] }
        return text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public static func replace(_ file: URL, with text: String) throws {
        let bytes = Data(text.utf8)
        guard bytes.count <= largestSize else {
            throw Problem("\(file.lastPathComponent) would be larger than \(largestSize) bytes.")
        }
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: folderPermissions])
        try Files.replace(file, with: bytes, permissions: filePermissions)
    }

    private static func text(of file: URL) -> String? {
        guard Files.isFileNotLink(file), let size = Files.size(of: file), size <= largestSize,
              let bytes = FileManager.default.contents(atPath: file.path) else { return nil }
        return String(data: bytes, encoding: .utf8)
    }
}
