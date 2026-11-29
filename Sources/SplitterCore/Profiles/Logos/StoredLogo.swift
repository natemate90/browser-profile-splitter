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

    func store(_ logo: Logo, for profile: ProfileName) throws {
        let file = locations.logo(of: profile)
        try FileManager.default.createDirectory(at: locations.logos, withIntermediateDirectories: true)
        try Files.replace(file, with: logo.png, permissions: 0o600)
        output.line("Stored the logo at \(file.path)")
    }
}
