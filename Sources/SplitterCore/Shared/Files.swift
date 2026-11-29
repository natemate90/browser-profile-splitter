import Foundation

enum Files {
    static func isFolder(_ place: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: place.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func isFile(_ place: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: place.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    static func isFolderNotLink(_ place: URL) -> Bool {
        attributesWithoutFollowingLinks(of: place)?[.type] as? FileAttributeType == .typeDirectory
    }

    static func isFileNotLink(_ place: URL) -> Bool {
        attributesWithoutFollowingLinks(of: place)?[.type] as? FileAttributeType == .typeRegular
    }

    static func existsEvenAsLink(_ place: URL) -> Bool {
        attributesWithoutFollowingLinks(of: place) != nil
    }

    static func size(of place: URL) -> Int? {
        (attributesWithoutFollowingLinks(of: place)?[.size] as? NSNumber)?.intValue
    }

    static func isOwnFolderNotLink(_ place: URL) -> Bool {
        let owner = attributesWithoutFollowingLinks(of: place)?[.ownerAccountID] as? NSNumber
        return isFolderNotLink(place) && owner?.uint32Value == getuid()
    }

    static func lastChange(of place: URL) -> Date? {
        attributesWithoutFollowingLinks(of: place)?[.modificationDate] as? Date
    }

    static func firstLine(of file: URL) -> String? {
        guard let bytes = FileManager.default.contents(atPath: file.path) else { return nil }
        let text = String(decoding: bytes.prefix(4096), as: UTF8.self)
        return text.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init)
    }

    static func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private static func attributesWithoutFollowingLinks(of place: URL) -> [FileAttributeKey: Any]? {
        try? FileManager.default.attributesOfItem(atPath: place.path)
    }
}
