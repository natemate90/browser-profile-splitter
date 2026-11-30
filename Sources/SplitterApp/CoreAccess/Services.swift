import Foundation
import SplitterCore

struct Services {
    let shipped: ShippedPrograms
    let places: StoragePlaces
    let profiles: (@escaping MessageSink) -> Profiles
    let router: (@escaping MessageSink) -> RouterSetup
    let updates: (@escaping MessageSink) -> UpdateService
    let uninstall: (@escaping MessageSink) -> Uninstall
    let installedParts: (@escaping MessageSink) -> InstalledParts
    let newerAppVersion: () throws -> String?
    let settings: UserDefaults

    static var ofThisMac: Services {
        Services(shipped: .ofThisProcess, places: .ofCurrentUser, profiles: { Profiles(messages: $0) },
                 router: { RouterSetup(messages: $0) }, updates: { Updates(messages: $0) },
                 uninstall: { Uninstall(messages: $0) }, installedParts: { InstalledParts(messages: $0) },
                 newerAppVersion: { try AppRelease().newerVersion() }, settings: .standard)
    }
}
