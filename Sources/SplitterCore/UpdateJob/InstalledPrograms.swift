import Foundation

struct InstalledPrograms {
    static let folderPermissions = 0o700
    static let programPermissions = 0o700

    let locations: Locations
    private let files = FileManager.default

    func install(psplit: URL, launcher: URL) throws {
        let copies = [(source: psplit, target: locations.installedPsplit),
                      (source: launcher, target: locations.installedLauncher)]
        for copy in copies where !Files.isFile(copy.source) {
            throw Problem("the program \(copy.source.lastPathComponent) was not found at \(copy.source.path).")
        }
        try makeFolder()
        let waiting = copies.filter { !isSameFile($0.source, $0.target) }
        let drafts = waiting.map { draft(for: $0.target) }
        do {
            for (copy, draft) in zip(waiting, drafts) {
                try makeVerifiedCopy(of: copy.source, at: draft)
            }
            for (copy, draft) in zip(waiting, drafts) {
                try put(draft, inPlaceOf: copy.target)
            }
        } catch {
            drafts.forEach { try? files.removeItem(at: $0) }
            throw error
        }
    }

    private func makeFolder() throws {
        let folder = locations.programs
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        guard Files.isOwnFolderNotLink(folder) else {
            throw Problem("\(folder.path) is a link or is not yours.")
        }
        try files.setAttributes([.posixPermissions: InstalledPrograms.folderPermissions], ofItemAtPath: folder.path)
    }

    private func isSameFile(_ source: URL, _ target: URL) -> Bool {
        source.resolvingSymlinksInPath().path == target.resolvingSymlinksInPath().path
    }

    private func draft(for target: URL) -> URL {
        target.appendingPathExtension("new-\(ProcessInfo.processInfo.processIdentifier)")
    }

    private func makeVerifiedCopy(of source: URL, at draft: URL) throws {
        let original = try FileDigest.sha256(of: source)
        try? files.removeItem(at: draft)
        try files.copyItem(at: source, to: draft)
        try files.setAttributes([.posixPermissions: InstalledPrograms.programPermissions], ofItemAtPath: draft.path)
        guard try FileDigest.sha256(of: draft) == original else {
            throw Problem("the copy of \(source.path) does not match the original (SHA-256). Nothing was installed.")
        }
    }

    private func put(_ draft: URL, inPlaceOf target: URL) throws {
        guard rename(draft.path, target.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}
