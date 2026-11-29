import Foundation

public struct ProfileDataFolder: Equatable {
    public let profile: ProfileName
    public let folder: URL
    public let bytes: Int64?
}

public struct UninstallPlan {
    public let agentFile: URL?
    public let routerApp: URL?
    public let routerFolderLink: URL?
    public let profileData: [ProfileDataFolder]
    public let deletesData: Bool
    public let leftAlone: [LeftAloneItem]
    public let reasonsThatStopIt: [String]
    public let defaultBrowser: DefaultBrowserState

    let identity = UUID()
    let items: [RemovableItem]

    public var placesToRemove: [URL] { items.map(\.place) }
    public var keptData: [ProfileDataFolder] { deletesData ? [] : profileData }
    public var needsWordThatAnotherBrowserIsTheDefault: Bool { routerApp != nil && defaultBrowser == .unknown }
}
