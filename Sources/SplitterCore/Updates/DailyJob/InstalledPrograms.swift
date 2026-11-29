import Foundation

struct InstalledPrograms {
    let locations: Locations
    var copy: (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) }
    private let files = FileManager.default

    var places: [URL] { [locations.installedPsplit, locations.installedLauncher, locations.installedLinkRouter] }

    func install(_ shipped: ShippedPrograms, at time: Date) throws {
        let copies = pairs(for: shipped)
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
        try Files.replace(locations.installTime, with: Data("\(Timestamp.wholeSeconds(time))\n".utf8))
    }

    func places(differingFrom shipped: ShippedPrograms) -> [URL] {
        pairs(for: shipped).filter { !holdSameBytes($0.source, $0.target) }.map(\.target)
    }

    private func pairs(for shipped: ShippedPrograms) -> [(source: URL, target: URL)] {
        Array(zip([shipped.psplit, shipped.launcher, shipped.linkRouter], places)).map { (source: $0.0, target: $0.1) }
    }

    private func holdSameBytes(_ source: URL, _ target: URL) -> Bool {
        guard let original = try? FileDigest.sha256(of: source) else { return false }
        return (try? FileDigest.sha256(of: target)) == original
    }

    private func makeFolder() throws {
        let folder = locations.programs
        try Files.makeFolder(folder)
        guard Files.isOwnFolderNotLink(folder) else {
            throw Problem("\(folder.path) is a link or is not yours.")
        }
        try Files.setPermissions(Permissions.folder, of: folder)
    }

    private func isSameFile(_ source: URL, _ target: URL) -> Bool {
        source.resolvingSymlinksInPath().path == target.resolvingSymlinksInPath().path
    }

    private func draft(for target: URL) -> URL {
        target.appendingPathExtension("new-\(UUID().uuidString)")
    }

    private func makeVerifiedCopy(of source: URL, at draft: URL) throws {
        let original = try FileDigest.sha256(of: source)
        try copy(source, draft)
        try Files.setPermissions(Permissions.program, of: draft)
        guard try FileDigest.sha256(of: draft) == original else {
            throw Problem("the copy of \(source.path) does not match the original (SHA-256). Nothing was installed.")
        }
    }

    private func put(_ draft: URL, inPlaceOf target: URL) throws {
        guard rename(draft.path, target.path) == 0 else { throw Files.lastProblem() }
    }
}
