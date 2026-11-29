import Foundation

public struct StoragePlaces: Equatable {
    public let profileAppsAndRouter: URL
    public let everythingElse: URL
    public let dailyCheck: URL

    public static var ofCurrentUser: StoragePlaces {
        StoragePlaces(locations: .ofCurrentUser)
    }

    init(locations: Locations) {
        profileAppsAndRouter = locations.launchers
        everythingElse = locations.base
        dailyCheck = locations.updateAgent
    }
}
