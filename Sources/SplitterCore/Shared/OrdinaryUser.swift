import Foundation

struct OrdinaryUser {
    let userID: uid_t
    let home: URL

    func require() throws {
        guard userID != 0 else {
            throw Problem("this must not run as root.")
        }
        guard Files.isOwnFolderNotLink(home) else {
            throw Problem("the home folder is not valid.")
        }
    }
}
