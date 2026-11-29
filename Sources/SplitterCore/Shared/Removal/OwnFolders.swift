import Foundation

struct OwnFolders {
    let locations: Locations

    func require() throws {
        guard Files.hasNoLinkOnItsPath(locations.home) else {
            throw Problem("the path of the home folder holds a link: \(locations.home.path)")
        }
        for folder in [locations.base, locations.launchers] where Files.existsEvenAsLink(folder) {
            guard Files.isOwnFolderNotLink(folder), Files.hasNoLinkOnItsPath(folder) else {
                throw Problem("\(folder.path) is a link or is not yours. Nothing was changed.")
            }
        }
    }
}
