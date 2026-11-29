import Foundation

struct StoredLogo {
    let locations: Locations
    let output: Output

    func file(of profile: ProfileName) throws -> URL? {
        let file = locations.logo(of: profile)
        guard Files.existsEvenAsLink(file) else { return nil }
        guard Files.isFileNotLink(file) else {
            throw Problem("\(file.path) is not a plain file. Nothing was changed.")
        }
        return file
    }

    func requireNone(for profile: ProfileName) throws {
        let file = locations.logo(of: profile)
        if Files.existsEvenAsLink(file) {
            throw Problem("a logo for \"\(profile.text)\" already exists: \(file.path). Delete that file first.")
        }
    }

    func requireFolderThatIsNoLink() throws {
        let isLink = { (folder: URL) in Files.existsEvenAsLink(folder) && !Files.isFolderNotLink(folder) }
        if isLink(locations.base) || isLink(locations.logos) {
            throw Problem("\(locations.base.path) or its logos folder is a link. Nothing was changed.")
        }
    }

    func apply(_ change: LogoChange, for profile: ProfileName) throws {
        switch change {
        case .keep: return
        case .replace(let logo): try store(logo, for: profile)
        case .remove: try remove(for: profile)
        }
    }

    private func store(_ logo: Logo, for profile: ProfileName) throws {
        try requireFolderThatIsNoLink()
        _ = try self.file(of: profile)
        let file = locations.logo(of: profile)
        try Files.makeFolder(locations.logos)
        try Files.replace(file, with: logo.png)
        output.line("Stored the logo at \(file.path)")
    }

    private func remove(for profile: ProfileName) throws {
        guard let file = try self.file(of: profile) else { return }
        try FileManager.default.removeItem(at: file)
        output.line("Removed the logo at \(file.path)")
    }
}
