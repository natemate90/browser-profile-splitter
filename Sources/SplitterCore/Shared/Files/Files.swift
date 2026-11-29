import Foundation

enum Permissions {
    static let folder = 0o700
    static let file = 0o600
    static let program = 0o700
}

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

    static func isLink(_ place: URL) -> Bool {
        attributesWithoutFollowingLinks(of: place)?[.type] as? FileAttributeType == .typeSymbolicLink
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

    static func isOwnFileNotLink(_ place: URL) -> Bool {
        let owner = attributesWithoutFollowingLinks(of: place)?[.ownerAccountID] as? NSNumber
        return isFileNotLink(place) && owner?.uint32Value == getuid()
    }

    static func hasNoLinkOnItsPath(_ folder: URL) -> Bool {
        guard let real = realpath(folder.path, nil) else { return false }
        defer { free(real) }
        return String(cString: real) == folder.path
    }

    static func lastChange(of place: URL) -> Date? {
        attributesWithoutFollowingLinks(of: place)?[.modificationDate] as? Date
    }

    static func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    static func firstLine(of file: URL) -> String? {
        guard let bytes = FileManager.default.contents(atPath: file.path) else { return nil }
        let text = String(decoding: bytes.prefix(4096), as: UTF8.self)
        return text.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init)
    }

    static func setPermissions(_ permissions: Int, of place: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: place.path)
    }

    static func makeFolder(_ folder: URL, permissions: Int = Permissions.folder) throws {
        let missing = foldersMissing(onTheWayTo: folder)
        guard !missing.isEmpty else {
            guard isFolder(folder) else { throw POSIXError(.ENOTDIR) }
            return
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try missing.forEach { try setPermissions(permissions, of: $0) }
    }

    static func write(_ text: String, to file: URL) throws {
        try makeFolder(file.deletingLastPathComponent())
        try replace(file, with: Data(text.utf8))
    }

    static func replace(_ file: URL, with bytes: Data, permissions: Int = Permissions.file) throws {
        let draft = file.appendingPathExtension("new-\(UUID().uuidString)")
        do {
            try create(draft, holding: bytes, permissions: permissions)
            guard rename(draft.path, file.path) == 0 else { throw lastProblem() }
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }

    static func create(_ file: URL, holding bytes: Data, permissions: Int = Permissions.file) throws {
        let descriptor = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(permissions))
        guard descriptor >= 0 else { throw lastProblem() }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard fchmod(descriptor, mode_t(permissions)) == 0 else { throw lastProblem() }
        try handle.write(contentsOf: bytes)
    }

    static func lastProblem() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    private static func foldersMissing(onTheWayTo folder: URL) -> [URL] {
        var missing: [URL] = []
        var place = folder.standardizedFileURL
        while !existsEvenAsLink(place), place.path != "/" {
            missing.append(place)
            place = place.deletingLastPathComponent()
        }
        return missing
    }

    private static func attributesWithoutFollowingLinks(of place: URL) -> [FileAttributeKey: Any]? {
        try? FileManager.default.attributesOfItem(atPath: place.path)
    }
}
